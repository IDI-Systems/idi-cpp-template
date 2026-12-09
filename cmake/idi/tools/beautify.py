#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Beautify: blank lines in C/C++ code that clang-format has no rule for. Part of the IDI CMake framework
# (cmake/idi/tools); run by the beautify and beautify-report lint modes in cmake/idi/scripts/lint.cmake (and by
# format-check when IDICMAKE_LINT_BEAUTIFY_CHECK is ON).
#
"""Blank-line beautifier for C/C++, built on tree-sitter. It only ever inserts empty lines; clang-format owns
everything else and runs before and after it.

Rules:
  1. A blank line before and after each if/for/while/do/switch statement, unless it is the first or last
     statement of its block or the first statement after a case label. A comment directly above the
     statement moves with it, so the blank line goes above the comment.
  2. A blank line after the declarations at the top of a function or lambda body, or of a macro
     block such as Catch2's TEST_CASE(...) { ... } and SECTION(...) { ... }.

Safety: a blank line is only inserted above a node that begins its line, never inside a multi-line
token (string, raw string, comment), a parse error or a clang-format off region, never after a line
continuation, and never next to a statement that contains a parse error (usually an unexpanded macro,
or syntax the grammar lacks such as '->*').

usage: beautify.py [--check] [--min-score N] [--stats] [--files-from LIST] files...
       beautify.py --report [--json] [--json-out FILE] [--threshold N] [--top N] files | file:START-END | -
  (default)    rewrite the files; print each changed file
  --check      change nothing; print each file that needs blank lines and exit 1 if there are any
  --min-score  only add blank lines inside functions that score at least N (see Score)
  --report     change nothing; score functions, files and folders (text, or JSON with --json)
  --stats      print the blank lines left out, by reason, to stderr

Score (0-100, per function of 8+ code lines): how much the function looks like an unparagraphed wall of code.
It grows with the blank lines beautify would add per code line and shrinks with the blank lines the author
already put in, so a function its author grouped by hand scores low even where the rules would add lines.
On ACRE, 3-4% of hand-written functions (libidi, idi-dis, the 2025 acre-core) score 40 or more, against
14-22% of AI-written ones.

Exit codes: 0 done / clean / report written, 1 files need blank lines (--check), 2 error, 3 tree-sitter not
installed.
Needs the packages pinned in beautify-requirements.txt (next to this file); other versions give a warning,
since a different grammar can place blank lines differently.
"""

import argparse
import json
import re
import sys
from collections import Counter
from importlib import metadata
from pathlib import Path

REQUIREMENTS = Path(__file__).with_name("beautify-requirements.txt")

try:
    import tree_sitter
    import tree_sitter_cpp
except ImportError as error:
    print(f"beautify: {error.name} is not installed: install {REQUIREMENTS.name} (see the beautify-setup target)",
        file=sys.stderr)
    sys.exit(3)


def _check_versions():
    """Warn when the installed packages differ from the pinned ones."""
    if not REQUIREMENTS.exists():
        return
    for line in REQUIREMENTS.read_text().splitlines():
        line = line.split("#")[0].strip()
        if "==" not in line:
            continue
        name, pinned = (part.strip() for part in line.split("==", 1))
        try:
            installed = metadata.version(name)
        except metadata.PackageNotFoundError:
            installed = "unknown"
        if installed != pinned:
            print(f"beautify: warning: {name} {installed} is installed but {pinned} is pinned, so "
                "blank lines may differ from CI", file=sys.stderr)


CONTROL = {"if_statement", "for_statement", "for_range_loop", "while_statement", "do_statement", "switch_statement"}
FUNCTION_BODY_PARENTS = {"function_definition", "lambda_expression"}
TOP_LEVEL = {"translation_unit", "declaration_list"}  # declaration_list: a namespace body

parser = tree_sitter.Parser(tree_sitter.Language(tree_sitter_cpp.language()))
stats = Counter()  # blank lines wanted but left out, by reason (--stats)


def statement_lists(node):
    """Yield (block, statements) for every brace block and case body."""
    if node.type == "compound_statement":
        yield node, [c for c in node.children if c.is_named]
    elif node.type == "case_statement":
        after_colon = False
        statements = []
        for c in node.children:
            if after_colon and c.is_named:
                statements.append(c)
            if c.type == ":":
                after_colon = True
        yield node, statements
    for c in node.children:
        yield from statement_lists(c)


def is_function_body(block):
    parent = block.parent
    if parent is None:
        return False
    if parent.type in FUNCTION_BODY_PARENTS:
        return True
    # TEST_CASE("name", "[tag]") { ... } and SECTION("name") { ... } parse as a call missing its ';'
    # followed by a bare block
    prev = block.prev_named_sibling
    return (parent.type in TOP_LEVEL | {"compound_statement"} and prev is not None and prev.type == "expression_statement"
            and prev.named_child_count > 0 and prev.named_children[0].type == "call_expression"
            and prev.end_point.row == block.start_point.row)


def protected_rows(node, rows):
    """Rows that must not get a blank line above them: the 2nd..last rows of a multi-line token or error."""
    if node.is_error or node.child_count == 0 or node.type in ("string_literal", "raw_string_literal", "comment"):
        rows.update(range(node.start_point.row + 1, node.end_point.row + 1))
        if node.child_count == 0 or not node.is_error:
            return
    for c in node.children:
        protected_rows(c, rows)


def attached_top(statements, idx):
    """Index of the first comment in the run of comments directly above statements[idx]."""
    top = idx
    while top > 0:
        prev, cur = statements[top - 1], statements[top]
        if prev.type != "comment" or prev.end_point.row + 1 != cur.start_point.row:
            break
        top -= 1
    return top


def next_statement(statements, idx):
    """Index of the statement after statements[idx], skipping a comment trailing on the same line."""
    nxt = idx + 1
    if nxt < len(statements) and statements[nxt].type == "comment" and statements[nxt].start_point.row == statements[idx].end_point.row:
        nxt += 1
    return nxt if nxt < len(statements) else None


def blank_rows(tree, lines):
    """Rows (0-based) that should have an empty line above them."""
    rows = set()
    protected = set()
    protected_rows(tree.root_node, protected)
    # Leave '// clang-format off' regions alone, up to and including the line that turns it back on
    off_row = None
    for row, line in enumerate(lines):
        text = line.strip()
        if text.startswith((b"//", b"/*")) and b"clang-format off" in text:
            off_row = row
        elif off_row is not None and text.startswith((b"//", b"/*")) and b"clang-format on" in text:
            protected.update(range(off_row + 1, row + 1))
            off_row = None
    if off_row is not None:
        protected.update(range(off_row + 1, len(lines)))

    def want(statements, idx, neighbour):
        node = statements[idx]
        row = node.start_point.row
        line = lines[row]
        if node.has_error or statements[neighbour].has_error:
            stats["next to a parse error"] += 1
        elif row in protected:
            stats["inside a token, error or clang-format off region"] += 1
        elif node.start_point.column != len(line) - len(line.lstrip()):
            stats["not at the start of its line"] += 1
        elif row > 0 and lines[row - 1].rstrip(b"\r").endswith(b"\\"):
            stats["after a line continuation"] += 1
        else:
            rows.add(row)

    for block, statements in statement_lists(tree.root_node):
        for idx, stmt in enumerate(statements):
            if stmt.type in CONTROL and not stmt.has_error:
                top = attached_top(statements, idx)
                if top > 0:
                    want(statements, top, top - 1)
                nxt = next_statement(statements, idx)
                if nxt is not None:
                    want(statements, nxt, idx)

        if block.type == "compound_statement" and is_function_body(block):
            idx = 0
            while idx < len(statements) and statements[idx].type in ("declaration", "comment"):
                idx += 1
            if 0 < idx < len(statements) and any(s.type == "declaration" for s in statements[:idx]):
                # The comments right above the first statement belong to it
                while idx > 0 and statements[idx - 1].type == "comment":
                    idx -= 1
                if idx > 0:
                    want(statements, idx, idx - 1)
    return rows


# ---------------------------------------------------------------------------
# Scoring: how much a function looks like an unparagraphed wall of code
# ---------------------------------------------------------------------------
MIN_CODE_LINES = 8  # shorter functions don't need paragraphs and always score 0
FULL_NEED = 0.20  # blank lines beautify wants per code line that counts as fully dense
FULL_PARAGRAPHING = 0.25  # existing blank lines per code line that counts as fully paragraphed


def function_bodies(node):
    """Outermost function bodies: functions, methods and macro blocks such as TEST_CASE. Lambdas count toward
    the function they are in."""
    if node.type == "compound_statement" and is_function_body(node) and node.parent.type != "lambda_expression":
        yield node
        return
    for child in node.children:
        yield from function_bodies(child)


def function_name(body, lines):
    """The first line of what owns the body, trimmed: 'bool Foo::bar(int x) const noexcept {'."""
    owner = body.parent if body.parent.type in FUNCTION_BODY_PARENTS else body.prev_named_sibling or body
    text = lines[owner.start_point.row].strip().decode("utf-8", "replace")
    return text if len(text) <= 100 else text[:97] + "..."


def score_block(lines, first, last, wanted):
    """Metrics for the rows first..last (inside a function's braces)."""
    rows = range(first, last + 1)
    code = sum(1 for r in rows if lines[r].strip() and not lines[r].strip().startswith((b"//", b"/*", b"*")))
    blank = sum(1 for r in rows if not lines[r].strip())
    adds = sum(1 for r in wanted if first <= r <= last and lines[r].strip() and lines[r - 1].strip())
    run = longest = 0
    for r in rows:
        run = run + 1 if lines[r].strip() else 0
        longest = max(longest, run)
    score = 0
    if code >= MIN_CODE_LINES and adds > 0:
        need = min(1.0, (adds / code) / FULL_NEED)
        flat = max(0.0, 1.0 - (blank / code) / FULL_PARAGRAPHING)
        score = round(100 * need * flat)
    return {"code_lines": code, "blank_lines": blank, "adds": adds, "longest_run": longest, "score": score}


def analyse(source: bytes):
    """Parse once: (lines, rows beautify wants, scored functions)."""
    tree = parser.parse(source)
    lines = source.split(b"\n")
    rows = blank_rows(tree, lines)
    functions = []
    for body in function_bodies(tree.root_node):
        first, last = body.start_point.row + 1, body.end_point.row - 1
        if last < first:
            continue
        functions.append({"line": body.start_point.row + 1, "first": first, "last": last,
                          "name": function_name(body, lines), **score_block(lines, first, last, rows)})
    return lines, rows, functions


def analyse_snippet(source: bytes):
    """A snippet may be loose statements: score it as the body of a function, or by its own functions if it
    holds whole ones."""
    lines, rows, functions = analyse(source)
    if functions:
        return functions
    wrapped = b"void snippet() {\n" + source + b"\n}\n"
    w_lines, w_rows, w_functions = analyse(wrapped)
    for f in w_functions:
        f.update(line=1, name="(snippet)")
    return w_functions


def beautify(source: bytes, min_score: int = 0) -> bytes:
    """Insert the blank lines. With min_score, only inside functions that score at least that much."""
    lines, rows, functions = analyse(source)
    if min_score > 0:
        rows = {r for r in rows if any(f["first"] <= r <= f["last"] and f["score"] >= min_score for f in functions)}
    out = []
    for row, line in enumerate(lines):
        if row in rows and row > 0 and lines[row - 1].strip() and line.strip():
            out.append(b"\r" if lines[row - 1].endswith(b"\r") else b"")  # keep CRLF files CRLF
        out.append(line)
    return b"\n".join(out)


# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
def summarise(functions):
    """Roll function metrics up: the score weighted by code lines, and how many functions are dense."""
    code = sum(f["code_lines"] for f in functions)
    weighted = sum(f["score"] * f["code_lines"] for f in functions)
    return {"functions": len(functions), "code_lines": code, "adds": sum(f["adds"] for f in functions),
            "score": round(weighted / code) if code else 0}


def report(targets, threshold, as_json, top, json_out=None):
    files = []
    for path, line_range in targets:
        if path == "-":
            functions = analyse_snippet(sys.stdin.buffer.read())
        else:
            _, _, functions = analyse(Path(path).read_bytes())
        if line_range:
            low, high = line_range
            functions = [f for f in functions if f["first"] + 1 <= high and f["last"] + 1 >= low]
        for f in functions:
            f["dense"] = f["score"] >= threshold
            del f["first"], f["last"]
        files.append({"path": path, "range": line_range, **summarise(functions),
                      "dense_functions": sum(f["dense"] for f in functions), "function_list": functions})

    folders = {}
    for entry in files:
        folder = str(Path(entry["path"]).parent) if entry["path"] != "-" else "-"
        folders.setdefault(folder, []).extend(entry["function_list"])
    folder_list = [{"path": k, **summarise(v), "dense_functions": sum(f["dense"] for f in v)}
                   for k, v in sorted(folders.items())]
    everything = [f for entry in files for f in entry["function_list"]]
    total = {**summarise(everything), "dense_functions": sum(f["dense"] for f in everything)}

    result = {"threshold": threshold, "total": total, "folders": folder_list, "files": files}
    if json_out:
        with open(json_out, "w", encoding="utf-8") as f:
            json.dump(result, f, indent=1)
    if as_json:
        json.dump(result, sys.stdout, indent=1)
        print()
        return

    print(f"Beautify score: 0 = paragraphed or nothing to add, 100 = a wall of code. Dense: score >= {threshold}.")
    print(f"\nTotal: score {total['score']}, {total['dense_functions']} of {total['functions']} functions dense, "
          f"{total['adds']} blank lines to add over {total['code_lines']} code lines")
    print("\nFolders (score weighted by code lines):")
    for f in sorted(folder_list, key=lambda x: -x["score"]):
        print(f"  {f['score']:3}  {f['dense_functions']:3}/{f['functions']:<4} dense  {f['path']}")
    print(f"\nDensest functions (top {top}):")
    ranked = sorted(((f, e["path"]) for e in files for f in e["function_list"]), key=lambda x: -x[0]["score"])
    for f, path in ranked[:top]:
        if f["score"] == 0:
            break
        print(f"  {f['score']:3}  {path}:{f['line']}  {f['code_lines']} lines, {f['blank_lines']} blank, "
              f"+{f['adds']}  {f['name']}")


def parse_target(arg):
    """'file.cpp', 'file.cpp:120-180' or '-' (stdin) -> (path, (low, high) or None)."""
    match = re.fullmatch(r"(.+):(\d+)-(\d+)", arg)
    if match and not Path(arg).exists():
        return match.group(1), (int(match.group(2)), int(match.group(3)))
    return arg, None


def main(argv):
    parser_ = argparse.ArgumentParser(prog="beautify.py", description=__doc__.split("\n\n")[0])
    parser_.add_argument("files", nargs="*", help="files; with --report also file:START-END or - (stdin)")
    parser_.add_argument("--files-from", metavar="LIST", help="read more files from LIST, one per line")
    parser_.add_argument("--check", action="store_true", help="change nothing; list files that need blank lines")
    parser_.add_argument("--min-score", type=int, default=0,
                         help="only add blank lines inside functions scoring at least this (0 = everywhere)")
    parser_.add_argument("--report", action="store_true", help="score functions, files and folders; change nothing")
    parser_.add_argument("--threshold", type=int, default=40, help="score that counts as dense in the report")
    parser_.add_argument("--json", action="store_true", help="report as JSON")
    parser_.add_argument("--json-out", metavar="FILE", help="also write the report as JSON to FILE")
    parser_.add_argument("--top", type=int, default=15, help="densest functions to list in the text report")
    parser_.add_argument("--stats", action="store_true", help="print the blank lines left out, by reason")
    args = parser_.parse_args(argv)
    _check_versions()
    if args.files_from:
        try:
            with open(args.files_from, encoding="utf-8") as f:
                args.files += [line.strip() for line in f if line.strip()]
        except OSError as error:
            print(f"beautify: {error}", file=sys.stderr)
            return 2
    if not args.files:
        parser_.error("no files given")

    if args.report:
        try:
            report([parse_target(a) for a in args.files], args.threshold, args.json, args.top, args.json_out)
        except OSError as error:
            print(f"beautify: {error}", file=sys.stderr)
            return 2
        return 0

    failed = False
    for path in args.files:
        try:
            with open(path, "rb") as f:
                source = f.read()
        except OSError as error:
            print(f"beautify: {error}", file=sys.stderr)
            return 2
        result = beautify(source, args.min_score)
        if result != source:
            if args.check:
                print(path)
                failed = True
            else:
                with open(path, "wb") as f:
                    f.write(result)
                print(path)
    if args.stats:
        for reason, count in stats.most_common():
            print(f"skipped {count}: {reason}", file=sys.stderr)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
