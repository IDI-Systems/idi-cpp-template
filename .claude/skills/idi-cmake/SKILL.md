---
name: idi-cmake
description: How the IDI C++ CMake template/framework (cmake/idi/, idi_* functions, IDICMAKE_* variables) works and how to work inside a project built on it. Use whenever editing CMakeLists.txt or *.cmake files in a project that has cmake/idi/idi-template.cmake; adding or changing a component, sources, headers, or public (shared-library) headers; adding a dependency (idi_add_first_party_dependency / idi_add_third_party_dependency); adding tests, demos, or coverage; running or configuring lint (clang-format/clang-tidy), coverage or Doxygen docs; changing build type (exe/static/shared), options, compile flags, or platform_config.h defines; installing or consuming the project from another project; updating the framework (DO_FRAMEWORK_UPDATE); starting a new project from the template; or changing the framework itself. Also use it when you have finished changing C or C++ files in such a project, and before any commit that includes them: it says how to run beautify and lint on the files you touched.
---

# IDI C++ CMake framework

This project is built on the IDI C++ CMake template. This skill documents the
framework version shipped alongside it in `cmake/idi/` (see
`cmake/idi/version.cmake`). **If anything here disagrees with the code in
`cmake/idi/`, the code wins** — read the function before relying on a detail.

## Mental model

- **Components** are CMake `OBJECT` libraries (`<proj>_<component>`) living in
  `src/<component>/`. Every component links PUBLIC into one **core** static
  library.
- The project type comes from `platform-config.cmake`:

  | `IDICMAKE_IS_LIBRARY` / `IDICMAKE_IS_SHARED` | Core target | Final target |
  |---|---|---|
  | false / false (exe) | `<proj>_core` STATIC | `<proj>` executable from `src/main/main.cpp` |
  | true / false (static) | `<proj>` STATIC (core *is* the product) | — |
  | true / true (shared) | `<proj>_core` STATIC | `<proj>` SHARED (whole-archive of core, hidden visibility) + `<proj>_public` INTERFACE target |

- Headers live under `src/<component>/include/<proj>/` (C++ API, usable by
  static consumers and other components) and
  `src/<component>/include/<proj>/public/` (C-ABI exported API of the shared
  library, decorated with `<CNS>_EXPORT`).
- A shared library's C++ contract headers (for consumers that must not link it,
  e.g. a plugin opened by a loader) go in a `HEADER_ONLY` component named
  `contracts` → consumers link `<proj>_contracts`, never `<proj>_public`.
- `<proj>` = `IDICMAKE_PROJECT_NAME`. `<P>` = its upper-case form (option
  prefix). `<CNS>` = upper-case `vendor_app` C namespace (macro prefix, e.g.
  `IDI_APP`). C++ namespace is `vendor::app`.
- Configure order: `platform-options.cmake` → `platform-local-options.cmake`
  → platform config → `project()` → options → `idi_new_component` → Catch2 →
  `src/` (components, then main) → `demo/` → `lib/libraries.cmake`. Optional
  `cmake-hooks/*.cmake` run at each step; see `reference/layout.md`.

## Who owns which file — read before editing

The framework updater **deletes and replaces** template-owned files. In a
derived project, never put project changes in them; use a hook, platform file,
or component instead.

| Template-owned (overwritten on update) | Project-owned (safe to edit) |
|---|---|
| `cmake/idi/**` | `platform-config*.cmake`, `platform-options.cmake`, `platform-local-options.cmake` (gitignored) |
| `src/base/**` (the base component) | `platform-compile-options.cmake` |
| root `CMakeLists.txt` | root `version.cmake` (project version) |
| `src/CMakeLists.txt` | `src/components.cmake`, `src/main/**`, every other `src/<component>/` |
| `lib/.gitignore` | `lib/libraries.cmake`, `demo/**`, `cmake-hooks/**` |
| `.claude/skills/idi-cmake/**` (this skill) | CI files, `README.md`, dotfiles, `CLAUDE.md` |
| `cmake/idi/tools/*` (help/lint/coverage/docs/update scripts), `cmake/idi/CHANGELOG.md` | `new_component.{sh,bat}`, `docs/` |

**`src/base/` is not for project code.** Never add new sources or headers there, not even
small shared ones (logging config, common types): the updater deletes the whole folder and
replaces it with the template's copy, so anything added is lost. Put shared code in a
project component — an existing low-level one every user already depends on (e.g.
`utilities`), or a new `common` one (`./new_component.sh common`, then add it to the
dependents' `idi_component(...)` lists).

Exception: when working **in the template repository itself** (the
`idi-cpp-template` / `cmake-cpp` repo), template-owned files are the product —
read `reference/maintaining.md` first.

## When you finish changing C/C++ code — always

Run these on every C or C++ file you created or changed (sources and headers), once your change is complete
and again before any commit that includes those files. Pass the files or their folders; never the whole
tree unless the user asked for that.

1. `cmake/idi/tools/lint.sh --beautify <files>` — clang-format, then beautify (adds blank lines around
   control statements and after a function's leading declarations, only in functions dense enough to score
   ≥ 40), then clang-format again. If it stops because tree-sitter is missing, run it once with
   `--setup-beautify` added; it installs the pinned packages into `build-lint/idi-beautify-venv`.
2. Check `git diff` on those files: it should only add blank lines and clang-format changes. Keep them.
3. `cmake/idi/tools/lint.sh <files>` — the format check and the clang-tidy gate. Fix what it reports (code,
   not `NOLINT`, unless the finding is wrong), then repeat from step 1 if you changed code.

Excluded files (`src/base/`, generated `*.out.*`, anything in `IDICMAKE_LINT_EXCLUDES`) are skipped
automatically. Don't commit until step 3 passes, or tell the user what still fails and why.

## Common tasks

Before writing any `idi_*` call, check the exact signature in
`reference/functions.md`. Argument lists are keyword-*mode* switches: a keyword
changes how every following bare argument is treated.

**Add a component** — scaffold it, don't hand-write it:
```sh
./new_component.sh foo                          # or: cmake -S . -B build -DNEW_COMPONENT_NAME=foo
```
Creates `src/foo/` from `cmake/idi/templates/template_component`. The script refuses an
existing `src/foo/` and invalid names; the raw cmake form overwrites without asking.
Then add `add_subdirectory(foo)` to `src/components.cmake` (the framework only
prints a reminder) and re-configure. Edit dependencies on other components in
`src/foo/CMakeLists.txt`: `idi_component(foo base other_component EXTERNAL_LIBRARIES spdlog::spdlog)`.
Component names in that list are bare (`base`, not `<proj>_base`).

**Add sources / headers** — list each file in the matching cmake file of a
project component, never `src/base` (globs are not used):
- `.cpp` → `src/foo/objects.cmake` via `idi_add_sources(...)`
- internal C++ API header → `src/foo/include/<proj>/include.cmake` via `idi_add_includes(...)`
- exported C header for the shared lib → `src/foo/include/<proj>/public/public.cmake` via `idi_add_public_includes(...)`
- a file needing `${VAR}`/`@VAR@` substitution → put it after `INTERNAL_CONFIGURE`; it is configured to `name.out.ext` next to the source (gitignored) and that output is compiled/included.
Headers that must stay private go anywhere in `src/foo/` *outside* `include/`.
Include paths are always `"<proj>/x.hpp"` or `"<proj>/public/x.h"`.

**Add a dependency** — in `lib/libraries.cmake`:
```cmake
idi_add_third_party_dependency(spdlog https://github.com/gabime/spdlog.git v1.12.0 DEP_OPTIONS "SPDLOG_NO_EXCEPTIONS ON")
idi_add_first_party_dependency(idi https://gitlab.idi-systems.com/idi/libidi.git master)
```
Then link it from the component (`EXTERNAL_LIBRARIES <target>`). Uses
FetchContent into `lib/third-party/` / `lib/first-party/` (gitignored), not
`find_package`. Catch2 v3 is already added by the framework.

**Add a test** — in `src/foo/tests/tests.cmake`:
`idi_component_test(foo "${CMAKE_CURRENT_LIST_DIR}/my_test.cpp")` (skipped in
shared builds) or `idi_component_test_public(...)` (always built). Catch2 v3
with `Catch2WithMain`; target `<proj>_foo_my_test`; run with `ctest -C Debug`.

**Add a demo** — in `demo/CMakeLists.txt`: `idi_demo(name "${CMAKE_CURRENT_LIST_DIR}/x.cpp")`,
or `idi_demo_public(...)` to link only `<proj>_public` (shared builds only;
proves the public API is self-sufficient). Built when `<P>_BUILD_DEMOS` is on.

**Add a `platform_config.h` define** — in `cmake-hooks/post-options.cmake`:
`idi_platform_config(<CNS>_HAS_FOO BOOL ${SOME_VAR})` (types `RAW`, `STRING`, `BOOL`).

**Change compile flags** — edit `platform-compile-options.cmake` (applied PRIVATE
to every framework target). Per-target tweaks: `cmake-hooks/post-target-compile-options.cmake`
(target name is `${compile_target}`). Defaults: C++20, `-Wall -Wextra -Wshadow -pedantic -Werror -fno-exceptions`, MSVC `/W4 /WX`.

**Switch build type** — edit `IDICMAKE_IS_LIBRARY`/`IDICMAKE_IS_SHARED`, or pass
`-DIDICMAKE_PLATFORM_CONFIG=platform-config.shared.cmake` (also `.static`, `.exe`). A relative
path is tried against the directory cmake runs in, then the build dir, then the source dir;
configure stops if none exists.

**Coverage** — `cmake/idi/tools/coverage.sh` (own `build-coverage/` dir; `--fail-under N`), or
`cmake -B build-cov -DCODE_COVERAGE=ON && cmake --build build-cov && cmake --build build-cov --target ccov-all`
(GCC/Clang only; forces Debug; use a separate build dir since the `-D` sticks in the cache).
Runs every ctest test; prints `Code Coverage: NN.NN%`.

**Lint** — `cmake/idi/tools/lint.sh` (format check + clang-tidy gate; `--fix --format-only`
reformats, `--clang-version N` pins tools, `--demos` adds `demo/` (off by default), files or folders as
arguments limit the check), or the
`format` / `format-check` / `tidy` / `tidy-report` / `lint` targets. **Beautify** adds the blank lines
clang-format has no rule for (around control statements, after a function's leading declarations), only in
functions dense enough to score ≥ 40: `lint.sh --setup-beautify --beautify-report [paths]` scores
functions/files/folders, `lint.sh --beautify [paths]` is the one-off fix (review the diff); targets
`beautify-report` / `beautify`. It is not part of `format-check` unless `IDICMAKE_LINT_BEAUTIFY_CHECK` is ON. Naming rules come from
the project's `.clang-tidy`; dirs/excludes/gate checks from `IDICMAKE_LINT_*` (set in
`cmake-hooks/post-options.cmake`). Code you write in a project should pass `lint.sh`.

**Sanitizers** — `cmake -B build-asan -DIDICMAKE_SANITIZERS="address;undefined" && cmake --build build-asan && ctest --test-dir build-asan`
(`thread` in its own build dir). Every target, dependencies included, gets the flags.

**Docs** — `cmake/idi/tools/docs.sh` or `cmake --build build --target docs` → `build/docs/html/`.
Documents component `include/` headers (public ones only for shared libraries); front page
`docs/mainpage.md`. Override Doxyfile keys with `DOXYGEN_<KEY>` in a hook.

**Update the framework** — `cmake/idi/tools/update.sh --check` previews (versions, every
changed/new/**deleted** file in the managed paths, changelog), then `update.sh` applies,
rebuilds and runs ctest (`--commit`, `--ref <tag>`, `--folder <dir>`, `--file <zip>`, `-y`).
It needs a clean git tree. Files it would delete in `src/base/` etc. are project files in the
wrong place: move them into a project component or hook *before* updating. Low-level form:
`cmake -B build -DDO_FRAMEWORK_UPDATE=ON` (+ `-DFRAMEWORK_UPDATE_MODE=url|file|folder` and
`FRAMEWORK_UPDATE_URL` / `_FILE_LOC` / `_FOLDER_LOC`, `-DFRAMEWORK_UPDATE_FORCE=ON`); it stops
after updating, run cmake again. Projects on ≤ 6.3.2 must use the cmake form once (with a local
folder or archive). Per-release manual steps: `cmake/idi/CHANGELOG.md`.

**List the settings** — `cmake/idi/tools/help.sh [--build-dir build] [word...]` (or `help.bat`, or the
`idi-help` target of a top-level build) prints every setting and action by group with defaults, and the
current values with `--build-dir`. The list is `cmake/idi/settings.cmake`; see "Settings list and help" in
`reference/build-install.md`.

**Start a new project from the template** — see "New project checklist" in
`reference/build-install.md`.

## Reference files

- `reference/functions.md` — every public `idi_*` function and macro: signature, keywords, behavior; coverage, lint and docs targets and variables.
- `reference/layout.md` — component anatomy, base component, `src/main`, hook order and scoping, scaffolding placeholders.
- `reference/build-install.md` — options and variables, the settings list and help, build types, generated headers (export/version/build info/umbrella), install layout, consuming from another project, CI, new-project checklist.
- `reference/maintaining.md` — changing the framework itself: versioning rules, updater, keeping this skill in sync, known issues.
