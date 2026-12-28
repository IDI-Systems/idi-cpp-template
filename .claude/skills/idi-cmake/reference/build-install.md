# Build, options, generated headers, install, consumption

## Build

```sh
cmake -S . -B build                         # add -A x64 on Windows
cmake --build build                         # --config Debug|Release for multi-config
ctest --test-dir build -C Debug
```
Outputs (top-level builds): executables/tests in `build/bin/`, libraries in `build/lib/`.
With Makefiles or Ninja and no `CMAKE_BUILD_TYPE`, a top-level build uses `IDICMAKE_DEFAULT_BUILD_TYPE` (since 6.11.0;
`Release`, or `Debug` with `IDICMAKE_SANITIZERS`). Set it in `platform-options.cmake`; empty leaves the type alone. A
type that is already set wins, `CODE_COVERAGE` forces `Debug`, and as a subproject the parent decides. MSVC with
Ninja stays `Debug` unless given a type: CMake sets that itself in `project()`.
Requires CMake ≥ 3.26 and a C++20 compiler (GCC 11+, Clang 11+, MSVC 2019+).

## Platform config variables (`platform-config.cmake`)

| Variable | Meaning |
|---|---|
| `IDICMAKE_PROJECT_NAME` | target names, include prefix, option prefix `<P>`; `idicmake` is reserved |
| `IDICMAKE_VENDOR_NAMESPACE` | C++ outer namespace (`idi`) |
| `IDICMAKE_APP_NAMESPACE` | C++ inner namespace (`app`); empty → vendor only |
| `IDICMAKE_IS_LIBRARY` | library vs executable |
| `IDICMAKE_IS_SHARED` | shared vs static (requires `IS_LIBRARY`) |

Select an alternate file with `-DIDICMAKE_PLATFORM_CONFIG=<path>` (top-level only, not
kept in the cache: pass it on every configure). A relative path is tried against the
directory cmake is run from, then the build dir, then the source dir; configure stops
with `FATAL_ERROR` if none exists.

## Cache options (`<P>` = upper-case project name)

| Option | Default | Effect |
|---|---|---|
| `<P>_BUILD_TESTS` | 1 top-level, 0 as subproject | build component tests |
| `<P>_BUILD_DEMOS` | 1 top-level, 0 as subproject | add `demo/` |
| `<P>_BUILD_DOCS` | 1 top-level, 0 as subproject | add the `docs` target (needs Doxygen) |
| `<P>_USE_GIT_VERSIONING` | 1 | git hash/branch/dirty into build info |
| `<P>_USE_BUILD_TIMESTAMPS` | 0 | UTC build time into build info |
| `<P>_FORCE_PIC` | 0 | PIC for static builds linked into a shared lib |
| `<P>_GENERATE_UMBRELLA_HEADER` | 1 | shared builds: generate `<proj>/<proj>.h` |
| `<P>_CI_GIT_BRANCH_NAME` | "" | override branch name (CI detached HEAD) |
| `<P>_DO_TEMPLATE_COMPONENT_TEST` | 0 | scaffold and build a throwaway `src/unit_test_component` (template CI) |

Declared from the settings list (below) with `idi_declare_setting()`, never `FORCE`d: a value passed
with `-D` or set as a normal variable by a consumer before `add_subdirectory` wins. After options load,
each is mirrored to `IDICMAKE_<OPTION>` (`IDICMAKE_BUILD_TESTS`, `IDICMAKE_BUILD_DEMOS`, `IDICMAKE_BUILD_DOCS`,
`IDICMAKE_USE_GIT_VERSIONING`, `IDICMAKE_USE_BUILD_TIMESTAMPS`, `IDICMAKE_DO_TEMPLATE_COMPONENT_TEST`,
`IDICMAKE_CI_GIT_BRANCH_NAME`, `IDICMAKE_FORCE_PIC`, `IDICMAKE_GENERATE_UMBRELLA_HEADER`) — use those in cmake code.
`IDICMAKE_IS_DYNAMIC` is the old name of `IDICMAKE_IS_SHARED`. Also set by the framework, for hooks:
`IDICMAKE_IS_SUBDIRECTORY` (added with `add_subdirectory()` by another project), `IDICMAKE_PREFIX` (`<P>`),
`IDICMAKE_CORE`, `IDICMAKE_EXTERNAL_LIB_DIR` / `IDICMAKE_EXTERNAL_THIRD_PARTY_LIB_DIR`.

## Settings list and help (since 6.8.0)

`cmake/idi/settings.cmake` lists every user-facing setting, action, build target and tool script, with a
group, a kind and a description. It only records data (`idi_setting()`, `idi_help_entry()`,
`idi_setting_internal()`); the framework takes the type, docstring and default of its cache entries from it.

```sh
cmake/idi/tools/help.sh                      # or help.bat, or: cmake -P cmake/idi/tools/help.cmake
cmake/idi/tools/help.sh --build-dir build    # adds the values in build/CMakeCache.txt, per IDI project
cmake/idi/tools/help.sh sync lint            # names containing a word, or a whole group
cmake --build build --target idi-help        # same with that build's values (top-level builds only)
```
Groups: `build`, `project`, `dependencies`, `lint`, `coverage`, `docs`, `sanitizers`, `update`, `scaffolding`,
`readonly`. Kinds: `cache` (kept in `CMakeCache.txt`), `project` (`<P>_` cache entry per IDI project),
`variable` (set in a platform file or hook, or `-D`), `action` (one-shot `-D`, cleared after use), `env`,
`read-only`. With `--build-dir`, `<P>_` values are listed for every IDI project in that build (found by
`<P>_USE_GIT_VERSIONING` + `<P>_GENERATE_UMBRELLA_HEADER` in the cache), nested ones and ones on older
framework versions included. The `idi-help` target exists only in top-level builds and only if no other
project made one first; nothing is printed while configuring except one hint line at top level.

Settings outside the `<P>_` table:
- Build: `IDICMAKE_PLATFORM_CONFIG` (above); `IDICMAKE_PROJECT_VERSION_MAJOR`, `IDICMAKE_PROJECT_VERSION_MINOR`,
  `IDICMAKE_PROJECT_VERSION_PATCH` in the root `version.cmake`; `IDICMAKE_GNU_PRIVATE_COMPILE_OPTIONS`,
  `IDICMAKE_MSVC_PRIVATE_COMPILE_OPTIONS`, `IDICMAKE_MSVC_PRIVATE_COMPILE_DEFINITIONS`,
  `IDICMAKE_PRIVATE_COMPILE_FEATURES` in `platform-compile-options.cmake`.
- Dependencies: `IDI_SYNC_DEPENDENCIES` (cache BOOL, default OFF, declared since 6.8.0; it stays in the cache
  once on, so turn it off again), `FETCHCONTENT_SOURCE_DIR_<NAME>` (local dependency path).
- Lint: `IDICMAKE_CLANG_TOOLS_VERSION`, `IDICMAKE_LINT_DEMOS`, `IDICMAKE_LINT_BEAUTIFY_CHECK`,
  `IDICMAKE_LINT_BEAUTIFY_MIN_SCORE`, `IDICMAKE_WARN_GIT_HOOKS` (cache); `IDICMAKE_LINT_DIRS`, `IDICMAKE_LINT_EXCLUDES`,
  `IDICMAKE_LINT_EXTENSIONS`, `IDICMAKE_LINT_TIDY_GATE_CHECKS` (hook variables); the tools found are cached as
  `IDICMAKE_CLANG_FORMAT_EXE`, `IDICMAKE_CLANG_TIDY_EXE`, `IDICMAKE_RUN_CLANG_TIDY`; the pre-commit hook reads
  the environment variable `IDI_LINT_BUILD_DIR` (default `build`).
- Coverage: `CODE_COVERAGE` (plain variable on purpose, not an `option()`; sticks once passed with `-D`),
  `IDICMAKE_COVERAGE_FAIL_UNDER`, `IDICMAKE_COVERAGE_CTEST_ARGS`; Clang's `llvm-cov` is cached as `IDICMAKE_LLVM_COV_PATH`.
- Docs: `IDICMAKE_DOCS_THEME` (cache), `IDICMAKE_DOCS_OUTPUT_DIR`, `IDICMAKE_DOCS_BRIEF`, `IDICMAKE_DOCS_INPUTS`, `DOXYGEN_<KEY>`.
- Sanitizers: `IDICMAKE_SANITIZERS` (cache).
- Update (actions): `DO_FRAMEWORK_UPDATE`, `FRAMEWORK_UPDATE_MODE`, `FRAMEWORK_UPDATE_URL`, `FRAMEWORK_UPDATE_FILE_LOC`,
  `FRAMEWORK_UPDATE_FOLDER_LOC`, `FRAMEWORK_UPDATE_FORCE`; `update.sh` reads the environment variable
  `IDI_TEMPLATE_UPDATE_URL`.
- Scaffolding: `NEW_COMPONENT_NAME` (action), `DO_TEMPLATE_COMPONENT_TEST` (same as `<P>_DO_TEMPLATE_COMPONENT_TEST`).

Details of the lint, coverage and docs variables: `functions.md`.

## Generated headers (base component)

The configured `*.out.*` files are written **into the source tree** next to their
templates and gitignored; never edit or commit them.

- `<proj>/public/export.h` → `<CNS>_EXPORT`. Windows shared builds:
  `__declspec(dllexport)` when `<CNS>_BUILDING_LIBRARY` is defined (the framework
  adds it PUBLIC to every compiled component, so core, the DLL and tests linking core
  get it; header-only components don't set it), `__declspec(dllimport)` otherwise
  (`<proj>_public`, installed consumers). Windows static/exe: empty. Elsewhere:
  `visibility("default")` when `<CNS>_IS_LIBRARY`, empty otherwise. Mark every
  exported C function with it. Shared builds compile with hidden visibility, so
  un-marked symbols are not exported.
- `<proj>/public/platform_config.h` → `<CNS>_PROJECT_NAME`, `_PROJECT_NAME_STR`,
  `_IS_LIBRARY`, `_IS_SHARED`, `_IS_DYNAMIC`, `_VENDOR_NAMESPACE`, `_APP_NAMESPACE`
  + anything added with `idi_platform_config()`.
- `<proj>/public/idi_version.h` → `<CNS>_VERSION_MAJOR/MINOR/PATCH` from `version.cmake`.
- `<proj>/public/version.h` → C API `<cns>_get_version_*`, `_get_git_hash_short/long`,
  `_get_git_branch`, `_get_git_is_dirty`, `_get_build_timestamp`; C++ equivalents in
  `<proj>/version.hpp` (`vendor::app::base`).
- `export.h`, `platform_config.h`, `idi_version.h`, `version.h` and `version.hpp` are
  forwarding headers that only include their `__*.out.*` file. They are byte-identical
  in every project, so since 6.3.2 they have **no `#pragma once`** (the `.out` files,
  unique per project, carry the guard): GCC merges `#pragma once` files with the same
  content, size and mtime second, which silently dropped a second project's `version.h`
  from a translation unit including both.
- `__build_info.out.h` is regenerated **at build time** by the `<proj>_GetBuildInfo`
  target (`cmake/idi/scripts/build-info.cmake`, declared as its `BYPRODUCTS`) and
  installed with the other public headers.
- Shared builds: umbrella header `build/generated/<proj>/<proj>.h` including every
  public header (except `__*` files); include as `"<proj>/<proj>.h"`.

## Install layout (`cmake --install build --prefix <dir>`)

- Headers: `includes/<proj>/<proj>/...` (note `includes`, not `include`). Static
  and exe builds install all `idi_add_includes` + public headers; shared builds
  install only public headers + the umbrella header, plus every header of a
  `HEADER_ONLY` component.
- Executable: `RUNTIME` (`bin/`). Shared lib: `.so` in `lib/`; on Windows the
  `.dll` in `bin/` and the import `.lib` in `lib/`. Static lib: the `.a`/`.lib` in
  `lib/` (one archive holding every component's objects; third-party dependencies
  are not bundled or installed).
- The base component's C API (`version.h`) is plain C (`<stdint.h>`, `<stdbool.h>`,
  `(void)` prototypes). Component public headers are C ABI consumed from C++ (see
  the note in the component template).
- No `install(EXPORT)`, no `<proj>Config.cmake`: **`find_package(<proj>)` is not
  supported.**

## Consuming from another project

Supported route is source inclusion:
```cmake
# in the consumer's lib/libraries.cmake (if it's an IDI project)
idi_add_first_party_dependency(mylib https://gitlab.example.com/group/mylib.git v1.2.0)
# or plain CMake
add_subdirectory(path/to/mylib)
```
As a subproject: tests and demos default off, output dirs are not overridden,
dependencies are fetched into the top-level project's `lib/` (under a plain CMake consumer, into the
subproject's own `lib/`), and a second include is skipped via `if(NOT TARGET <proj>)`. A plain consumer
can add several IDI projects side by side: a dependency both add (Catch2 at least) comes from the first.

Link targets: `<proj>` (the static or shared library), `<proj>_public` (shared:
only public headers — preferred for consumers), or individual `<proj>_<component>`
object libraries.

**Contracts of a run-time loaded shared library (plugins).** `<proj>_public`
links the shared library (its file only, not the static core or its
dependencies), so it is wrong for a host or another plugin that must not link a
plugin the loader opens at run time. Such a
project publishes its C++ contract headers (port definitions, interface
contracts, type ids, schemas) in a `HEADER_ONLY` component named `contracts`;
consumers link `<proj>_contracts`, an `INTERFACE` target that carries only
include dirs and its own header-only dependencies. Shared builds install its
headers under `includes/<proj>/<proj>/`.

## CI

`.github/workflows/cpp.yml`, `.gitlab-ci.yml`, `Jenkinsfile`, `JenkinsfileTemplate`
test the **template itself** across exe/static/shared × compilers. In a derived
project, rename every `TEMPLATE_PROJECT_*` flag to `<P>_*`, rename artifacts, and
trim the matrix to what the project ships.

GitLab jobs besides the build matrix: `format-check` (`lint.sh --format-only --clang-version 21`,
fails the pipeline), `tidy` (`lint.sh --tidy-only`, `allow_failure`), `coverage`
(`ccov-all-xml`; its `coverage:` regex matches the `Code Coverage: NN.NN%` line) and
`pages` (`docs` target → GitLab Pages from the default branch). GitHub has `lint` and `coverage` jobs.

## Tool scripts

`cmake/idi/tools/` (template-owned, updated): `help`, `lint`, `coverage`, `docs`, `update`
as `.sh` + `.bat`, plus the `pre-commit` hook (bash) and `help.cmake` (the script behind `help.*`
and `idi-help`). All take `--help`.
`cmake/idi/.gitattributes` keeps `.bat` CRLF and `.sh` LF. Root `new_component.{sh,bat} <name>`
(project-owned) wraps `-DNEW_COMPONENT_NAME`, refusing invalid names and existing folders.

## New project checklist

1. `platform-config.cmake`: set `IDICMAKE_PROJECT_NAME`, namespaces, type. Update
   or delete `platform-config.{exe,static,shared}.cmake`.
2. Configure once: `src/base/include/template_project/` is renamed to `<proj>` on
   disk — commit the rename (also for any component whose include dir is renamed).
3. `version.cmake`: project version.
4. Review `platform-compile-options.cmake` (`-Werror`, `-fno-exceptions`, C++20).
5. Write `src/main/main.cpp` (exe) and add components with `./new_component.sh <name>`.
6. Fix CI files (above). Replace `README.md`; keep `TEMPLATE_LICENSE` for the framework files.
7. Delete `cmake-hooks/` files you don't use (optional).
