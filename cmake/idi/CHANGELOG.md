# IDI CMake framework changelog

Framework versions only (not the project's own version). The update tool
(`cmake/idi/tools/update.sh` / `update.bat`) prints the entries between the project's
version and the incoming one. Each release lists what changed and, under
**Manual steps**, anything a project has to change by hand in files the updater does not own.

## 6.11.1

- **Fix, shared libraries:** `<proj>_public` links only the shared library (its import library on Windows). It also
  passed on the static core and everything that links to, so each consumer got its own second copy of the library, and
  since 6.5.0 (`dllimport`) MSVC stopped with `LNK2005` / `LNK1169` duplicate symbols when a consumer or an
  `idi_demo_public()` demo called the exported API.

### Manual steps

None for most projects. A target that links `<proj>_public` and also uses one of the project's dependencies directly
has to link that dependency itself now.

## 6.11.0

- **Build type:** top-level builds with a single-config generator (Makefiles, Ninja) and no `CMAKE_BUILD_TYPE` now
  use `Release`, or `Debug` when `IDICMAKE_SANITIZERS` is set. Before, they were compiled without optimisation, or with
  whatever type a dependency picked for the whole build (opus sets `Release`, unless `CFLAGS` is set). A type given in
  any way still wins, `CODE_COVERAGE` still forces `Debug`, and subprojects and multi-config generators (Visual Studio)
  are not affected. Neither is MSVC with Ninja, where CMake itself already defaults to `Debug`. New variable `IDICMAKE_DEFAULT_BUILD_TYPE` picks another default; empty turns this off.

### Manual steps

Builds that relied on having no build type now get `-O3 -DNDEBUG`: `assert()` is off, and GCC can report warnings it
only finds when optimising (errors with `-Werror`). Pass `-DCMAKE_BUILD_TYPE=Debug` where that matters, such as a CI job
that should run with assertions, or set `IDICMAKE_DEFAULT_BUILD_TYPE` in `platform-options.cmake`. Existing build
folders without a type switch to the default on their next configure.

## 6.10.0

- **Lint, git hooks:** a top-level configure now ends with a warning when the clone does not have the pre-commit hook
  (`cmake/idi/tools/pre-commit`, a clang-format check of the staged files), with the command that installs it
  (`cmake --build <build> --target install-git-hooks`). CI runs the same check and may fail without it. No warning in
  subprojects, on CI (`CI` or `JENKINS_URL` set), outside a git repository, or when a hook of your own calls
  `cmake/idi/tools/pre-commit`. Turn it off with `IDICMAKE_WARN_GIT_HOOKS=OFF`.
- **Fix, lint:** `install-git-hooks` puts the hook where git looks for it when `core.hooksPath` is relative and the
  project is in a subfolder of the repository, and leaves a hook of your own that calls
  `cmake/idi/tools/pre-commit` as it is instead of failing.

### Manual steps

None in the project. Each developer runs the `install-git-hooks` target once per clone.

## 6.9.0

- **Lint, beautify:** new `cmake/idi/tools/beautify.py` adds the blank lines clang-format has no rule for: before
  and after each `if`/`for`/`while`/`do`/`switch` (not first or last in a block, not right after a `case` label)
  and after the declarations at the top of a function, lambda or Catch2 `TEST_CASE`/`SECTION`. It only inserts
  empty lines, and only in functions whose density score is at least `IDICMAKE_LINT_BEAUTIFY_MIN_SCORE` (default
  40), so code a person grouped by hand is left alone. New targets: `beautify` (one-off fix: clang-format,
  beautify, clang-format), `beautify-report` (scores per function, file and folder; JSON in
  `<build>/beautify-report.json`; never fails) and `beautify-setup`; `lint.sh` / `lint.bat` gain `--beautify`,
  `--beautify-report`, `--min-score N` and `--setup-beautify`. Beautify is not part of `format` or `format-check`;
  `IDICMAKE_LINT_BEAUTIFY_CHECK=ON` adds it to `format-check`, `lint` and the pre-commit hook. It needs Python 3
  with the tree-sitter packages pinned in `cmake/idi/tools/beautify-requirements.txt`; `beautify-setup` installs
  them into `<build>/idi-beautify-venv` (or set `IDI_BEAUTIFY_PYTHON`).
- **Claude skill:** `idi-cmake` now tells Claude to run `lint.sh --beautify` and then `lint.sh` on the C/C++ files
  it changed, when it finishes a change and before committing.
- **Lint:** files given to the lint modes and `lint.sh` may be folders.

### Manual steps

None. Optional: `cmake/idi/tools/lint.sh --setup-beautify --beautify-report` shows which code is dense; if it is
worth it, run `lint.sh --beautify` once, review the diff and commit it.

## 6.8.1

- **Fix, dependencies:** a plain CMake consumer that adds two IDI projects side by side (`add_subdirectory(a)`,
  `add_subdirectory(b)`) failed to configure at the second project's Catch2: `lib/third-party/Catch2` did not exist, or,
  when configuring again, the binary directory `_deps/catch2` was already used. Each project loads its own copy of the
  framework there, and every load cleared the build-wide list of added dependencies (`IDICMAKE_DEP_NAME_LIST`), so the
  second project added its own copy of every dependency the first had added. The list is now cleared once per configure
  run, and a dependency added by the first project is used by the second, as it already was under an IDI consumer.
- **Tests:** `cmake/idi/tests/local_dependencies.cmake` covers two projects side by side, configured twice.

### Manual steps

None in the project. A plain consumer of several IDI projects needs every one of them on 6.8.1 or later, except the
first one it adds (6.6.0 or later is enough there): an older copy loaded after a newer one still clears the list.
## 6.8.0

- **Help:** `cmake/idi/tools/help.sh` / `help.bat` (or `cmake -P cmake/idi/tools/help.cmake`) lists every user-facing
  setting and action by group (build type, per-project options, dependencies, lint, coverage, docs, sanitizers, update,
  scaffolding, read-only), with its kind, type, default and description, then the build targets and tool scripts. No
  configured project needed. `--build-dir <dir>` adds the values in that build's cache, for every IDI project in it
  (nested ones included); words filter the list (`help.sh sync lint`). Top-level builds get an `idi-help` target that
  does the same for their build folder (not created as a subproject, or when another project made one first), and
  configure prints one line pointing to it.
- **Settings list:** `cmake/idi/settings.cmake` is the one list behind the help. The framework takes the type,
  docstring and default of its cache entries from it (`idi_declare_setting()`), with the same defaults as before and
  never `FORCE`d. One difference: when a consumer sets a normal variable (e.g. `MYLIB_BUILD_TESTS`) before
  `add_subdirectory`, the framework no longer adds a cache entry of that name next to it; the value used was and is
  the consumer's.
- **`IDI_SYNC_DEPENDENCIES`** is now a cache BOOL (default OFF) with a docstring, so `cmake -LAH`, ccmake and
  cmake-gui show it. Its meaning is unchanged; once turned on it still stays on until set OFF.
- **Tests:** `cmake -P cmake/idi/tests/settings.cmake` fails when the framework uses an `IDI_*` / `IDICMAKE_*` name
  that is not in the list (or marked internal there), when a listed setting is missing from the idi-cmake skill's
  docs, or when a tool script has no help entry. The template's CI runs it.

### Manual steps

None required. Optional: point to `cmake/idi/tools/help.sh` from the project's README. The template's CI files run
the new check (`.gitlab-ci.yml` job `framework-tests`, GitHub job `lint`); projects that copied those jobs may add the
same line.

## 6.7.0

- **Fix, dependencies:** deleting `lib/` (or a clone in it) and configuring an existing build folder failed with
  `Failed to get the hash for HEAD: fatal: not a git repository: '.git'` (CMake 3.30+ policy `CMP0168` NEW: "does not
  contain a CMakeLists.txt file"). FetchContent records the clone in the build folder, not in `lib/`, so it skipped the
  clone and ran its update step in an empty folder; deleting `_deps/<name>-subbuild` was the workaround. The framework
  now deletes those records whenever it has to clone.
- **Fix, dependencies:** `IDI_SYNC_DEPENDENCIES` no longer deletes the clone. FetchContent re-cloned it whenever the
  build folder had not cloned it itself (a new build folder, or the configured ref changed), so local branches, unpushed
  commits and stashes were lost. An existing clone is now synced with git: fetch, then check out the tag or commit, or
  fast-forward the branch. Sync stops instead when it would lose work: uncommitted or untracked files (as before),
  commits only a detached HEAD holds, or a local branch that cannot fast-forward. Third-party dependencies that do not
  match the configuration use the same sync, so local changes in one now stop configuring instead of being replaced.
- **Fix, dependencies:** git commands on a clone in `lib/` named its `.git` explicitly only in FetchContent. When the
  clone's `.git` was broken, git found the *project's* repository instead, and the checks reported (and fetched) that.
  Now a clone git cannot read gives its own warning: first-party is used as it is (configure once with
  `-DIDI_SYNC_DEPENDENCIES=ON` to delete and clone it again), third-party is cloned again.
- **Dependencies:** the "not on the same commit" warning says how to sync, and that `IDI_SYNC_DEPENDENCIES` stays in
  the cache. A branch that is behind its upstream is only fast-forwarded by itself when it is the branch the
  configuration names (before, any checked-out branch triggered a re-populate to the configured ref).
- **Tests:** `cmake/idi/tests/local_dependencies.cmake` covers these cases; it now runs inside a git repository, as
  projects do.

### Manual steps

None required. If a build folder failed with the error above, configure it again after updating; no need to delete
`_deps`.

## 6.6.0

- **Dependencies:** `FETCHCONTENT_SOURCE_DIR_<NAME>` (CMake's own variable) now redirects a first-party or third-party
  dependency to a local path, also when a dependency's dependency asks for it. The path is used as it is: no clone, git
  checks, update or `IDI_SYNC_DEPENDENCIES`, and an existing clone in `lib/` is ignored. Before, it was half applied: with
  no clone present configuring failed, and with one present the variable had no effect.
- **Dependencies:** new `idi_get_dependency_source_dir(<name> <out_var>)`. Use it with `DOWNLOAD_ONLY` dependencies instead
  of building the path from `IDICMAKE_EXTERNAL_LIB_DIR`, which a local path does not use.
- **Tests:** `cmake -P cmake/idi/tests/local_dependencies.cmake` (run by the template's CI).

### Manual steps

None required. Optional: replace hand-built `lib/` paths of `DOWNLOAD_ONLY` dependencies with
`idi_get_dependency_source_dir()`, so they follow a local path too.

## 6.5.0

- **Fix, lint:** build folders configured before 6.4.0 never wrote `compile_commands.json`, so
  `tidy` checked no files and passed. CMake leaves an empty `CMAKE_EXPORT_COMPILE_COMMANDS` cache
  entry in those folders, and the framework only turned it on when the variable was undefined. It
  now turns it on when the value is empty; an explicit `OFF` is kept.
- **Fix, lint:** a full `tidy` run that finds no files to check now fails when the lint folders
  hold sources (the compile database is stale or lists none of them), with a hint to re-configure.
  When only `demo/` has sources, it says to turn on `IDICMAKE_LINT_DEMOS`. `tidy-report` prints
  the same message without failing.
- **Lint:** `tidy` and `tidy-report` run `clang-tidy --verify-config` (clang-tidy 16+) on the
  root `.clang-tidy`, every `.clang-tidy` under the lint folders, and the gate list. A glob that
  matches no check or a misspelled option fails the gate; before, clang-tidy ignored it without a word.
- **Sanitizers:** new `IDICMAKE_SANITIZERS` (cache list: `address`, `undefined`, `leak`, `thread`;
  MSVC `address` only) builds every target, dependencies included, with the sanitizers so `ctest`
  runs under them. Undefined behaviour stops the program. Top-level builds only.
- **Component template:** generated components get a `tests/.clang-tidy` that turns off
  `bugprone-unchecked-optional-access` and `readability-function-cognitive-complexity` (both misfire on
  Catch2 tests), and their public header starts with a note that it is a C ABI consumed from C++ only.
- **Fix:** `<P>_DO_TEMPLATE_COMPONENT_TEST` (what CI passes) now scaffolds and builds `src/unit_test_component`;
  only the unprefixed `DO_TEMPLATE_COMPONENT_TEST` used to work, so CI never built the template component.
- **Fix, install:** the static library's archive is installed (`lib/`); shared builds install the `.so`, and on
  Windows the `.dll` and import `.lib` (the old rule named a `HEADERS` file set the target does not have). The
  generated `__build_info.out.h` is installed with the other public headers, since `version.h` includes it.
- **Fix, Windows:** `export.h` gives consumers of a shared library `__declspec(dllimport)`. The framework defines
  `<CNS>_BUILDING_LIBRARY` on every compiled component to select `dllexport` inside the project.
- **Fix:** the `src/CMakeLists.txt` and `src/base/CMakeLists.txt` version checks now run (in `idi_src()` and
  `idi_component(base)`); before, they ran before those files had set their version and never fired.
- **Fix:** a relative `IDICMAKE_PLATFORM_CONFIG` is tried against the directory cmake runs in, then the build dir,
  then the source dir; configure stops with the list of paths tried if none exists.
- The base C API (`version.h`) uses `(void)` prototypes and includes `<stdbool.h>`, so it compiles as C.

### Manual steps

Check the config first: `tidy` now fails on a `.clang-tidy` problem it used to ignore. Run
`cmake/idi/tools/lint.sh --tidy-only` after updating. Common fixes:
- `clang-analyzer-core-*`, `clang-analyzer-cplusplus-*` and `clang-analyzer-unix-*` match no checks
  (the analyzer names use a dot): use `clang-analyzer-core.*`, `clang-analyzer-cplusplus.*` and
  `clang-analyzer-unix.*`. Those groups start reporting in `tidy-report` once fixed.

Optional, to match new projects (all in files the updater does not own):
- Merge the template's `.clang-tidy`:
  - Protected methods take no `_` prefix (the `ProtectedMethodPrefix` line is removed).
  - Turn off checks that are noise for most code: `hicpp-*` (aliases of checks already on),
    magic numbers, identifier length, easily-swappable parameters, the low-level `pro-*` checks C
    APIs need, `use-enum-class` and `performance-enum-size`.
  - Set `modernize-use-using.IgnoreExternC: true`.
- Copy the template's `src/main/tests/.clang-tidy` into each existing component's `tests/` folder.
- `.gitlab-ci.yml`:
  - Remove `allow_failure: true` from the `tidy` job once the gate is clean.
  - Add the `sanitizers` job.
  - Check that the option prefix in `CMAKE_ARGS` is the upper-cased project name.
- `.github/workflows/cpp.yml` (if the project uses GitHub Actions): the same changes. Pin the lint job to clang 21
  (installed from apt.llvm.org), remove `continue-on-error` from the clang-tidy step and add the `sanitizers` job.
- Add the ABI note from the component template to existing public headers if they use C++ inside `extern "C"`.

## 6.4.0

Tooling for linting, coverage, API docs and updates, all shipped in `cmake/idi/` so existing projects get them through the updater.

- **Lint:** new targets `format`, `format-check`, `tidy` (gate checks, fails on findings),
  `tidy-report` (full `.clang-tidy` list, advisory), `lint` and `install-git-hooks` (opt-in
  clang-format pre-commit hook). They check `src/`; `demo/` only with `IDICMAKE_LINT_DEMOS=ON`
  (default OFF) or `lint.sh --demos`. Wrappers: `cmake/idi/tools/lint.sh` / `lint.bat`. Settings:
  `IDICMAKE_CLANG_TOOLS_VERSION`, `IDICMAKE_LINT_DIRS`, `IDICMAKE_LINT_DEMOS`, `IDICMAKE_LINT_EXCLUDES`,
  `IDICMAKE_LINT_TIDY_GATE_CHECKS`. Top-level builds now write `compile_commands.json`.
- **Coverage:**
  - `ccov-all` runs every test through `ctest`, so tests added with plain `add_test()` count too, and a failing test fails the target.
  - It writes the HTML and the Cobertura XML from one run and prints `Code Coverage: NN.NN%` for CI.
  - Exclude patterns are now absolute. Before, the gcovr XML report included test files.
  - Clang uses `llvm-cov gcov`, and lcov 2.x is supported.
  - New `IDICMAKE_COVERAGE_FAIL_UNDER` and `IDICMAKE_COVERAGE_CTEST_ARGS`.
  - Wrappers: `cmake/idi/tools/coverage.sh` / `coverage.bat`.
- **Docs:**
  - New `docs` target (Doxygen + doxygen-awesome-css, downloaded when first built).
  - It documents each component's public headers (shared builds) or all of its headers (static/exe builds) automatically.
  - New option `<P>_BUILD_DOCS`. Wrappers: `cmake/idi/tools/docs.sh` / `docs.bat`.
- **Updates:**
  - `cmake/idi/tools/update.sh` / `update.bat` add a guided update: preview, confirm, apply, rebuild and test, optional commit.
  - Updating from a GitHub archive (the default URL) works again; the archive's top-level folder was not handled before.
  - `FRAMEWORK_UPDATE_FILE_LOC` may now be absolute.
  - The updated paths are listed in `cmake/idi/updater/managed_paths.cmake`.
- **Component template:** generated components are clang-format clean.
- **Fix:** the build-info header (`__build_info.out.h`) is declared as a byproduct of the
  `<proj>_GetBuildInfo` step, so Ninja recompiles everything that includes it when the git state
  changes mid-build. Before, the base tests could fail with a dirty-flag mismatch after an edit to
  `src/base` in a dirty tree (e.g. right after a framework update).

### Manual steps

None required. Optional, to match new projects:
- Copy `new_component.sh` / `new_component.bat` (component scaffolding) to the project root.
- Merge the template's `.clang-tidy` (naming rules used by the `tidy` gate). Without naming
  options, `readability-identifier-naming` checks nothing.
- Add `build-*/` to `.gitignore` (the wrappers use `build-lint/` and `build-coverage/`). If you copy
  `new_component.bat`, add `*.bat text eol=crlf` to `.gitattributes` (`cmake/idi/` ships its own).
- Add the `format-check`, `tidy`, `coverage` and `pages` jobs from the template's `.gitlab-ci.yml`.
- A project that defines its own `docs`, `format`, `lint` (etc.) target keeps it; the framework skips
  targets whose names are taken.
