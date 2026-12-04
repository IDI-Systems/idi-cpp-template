# Maintaining the framework (template repository only)

Applies when editing the template repo itself (`IDI-Systems/idi-cpp-template`,
local checkout often `cmake-cpp`). In a derived project, do not edit these files —
fix them upstream and pull with the updater.

## What a framework change can touch

The updater (`cmake/idi/updater/updater_imp.cmake`) delivers only the paths listed in
`cmake/idi/updater/managed_paths.cmake`: `cmake/idi/`, `src/base/`,
`.claude/skills/idi-cmake/` (whole-directory replace), and `CMakeLists.txt`,
`src/CMakeLists.txt`, `lib/.gitignore` (file replace). The incoming list is used, so
adding a path takes effect in the same update (bump the updater version).
Changes anywhere else (platform files, hooks, `components.cmake`, `src/main`, CI,
README) reach **new** projects only; existing projects must be told to apply them
by hand.

## Always usable as a subproject

**Hard requirement:** the template, and every project made from it, must keep working when another CMake
project pulls it in with `add_subdirectory()`. That includes adding it directly, adding it through
`idi_add_first_party_dependency`, adding it with `FETCHCONTENT_SOURCE_DIR_<NAME>` set, and adding it from a
plain CMake consumer or another IDI project, nested any number of levels. Check every framework change
against the rules below, and design new features for this case from the start.

- **Paths.** The project's own files come from `CMAKE_CURRENT_SOURCE_DIR` / `CMAKE_CURRENT_LIST_DIR` /
  `PROJECT_*`. `CMAKE_SOURCE_DIR` and `CMAKE_BINARY_DIR` belong to the *consumer*. Use those only on purpose,
  e.g. for the shared `lib/` of IDI consumers, or for `_deps` and FetchContent's records.
  `IDICMAKE_IS_SUBDIRECTORY` says which case applies.
- **Names are global to the whole build.** This covers targets, cache entries, global properties, functions
  and macros:
  - Prefix targets with the project name (`<proj>_...`).
  - Create build-wide targets (`format`, `tidy`, `docs`, `ccov-all`, a help target, ...) in top-level builds
    only, and skip each one if its name is taken.
  - Cache options are `<P>_`-prefixed per project. Shared `IDICMAKE_*` / `IDI_*` ones are never `FORCE`d, so
    the consumer's value wins.
- **One framework copy per build.** In an IDI consumer, `IDICMAKE_TEMPLATE_LOADED` stops nested IDI projects
  from loading their own `cmake/idi`: they run on the *top-level* project's framework. So the framework must
  accept child projects written for older framework versions (their root `CMakeLists.txt`, `src/base`,
  platform files and hooks). Changing what those files must contain needs a MAJOR bump. A plain CMake
  consumer loads the child's own copy.
- **Top-level only.** Tests, demos and docs default off as a subproject. Output folders, sanitizers,
  `compile_commands.json`, lint/coverage/docs targets and anything that prints long output stay top-level
  only. Never fail a consumer's configure over something only the child's developers care about.
- **Leave the consumer alone.** Set flags, definitions and include paths on the framework's own targets,
  never directory-wide or through `CMAKE_*` cache entries.

How to test it: see "Testing a change".

## Version numbers

`cmake/idi/version.cmake` — framework semver:
- **MAJOR**: breaking change to any `idi_*` signature/behavior, project-owned file
  expectations, or any `*_REQ_CML_V` bump.
- **MINOR**: backward-compatible additions.
- **HOTFIX**: fixes only.

`IDICMAKE_ROOT_REQ_CML_V`, `IDICMAKE_SRC_REQ_CML_V`, `IDICMAKE_BASE_REQ_CML_V`:
bump when root `CMakeLists.txt`, `src/CMakeLists.txt`, or `src/base/CMakeLists.txt`
change, together with the `IDICMAKE_*_CML_V` value set inside that file. A bump
requires a MAJOR framework bump. The root value is checked in `idi-template.cmake`,
src in `idi_src()`, base in `idi_component_setup()` (component `base`).

`cmake/idi/updater/updater_version.cmake` — `IDICMAKE_CPP_UPDATER_VERSION`:
increment on **any** change to `updater.cmake` or `updater_imp.cmake`. The
incoming `updater_imp.cmake` only runs when this number differs from the
project's; otherwise the project's old copy runs and new update steps are
silently skipped.

The updater refuses to run when the incoming framework *and* updater versions
are not newer, so every release that should reach projects needs a version bump.

Every release also needs a `## <version>` section in `cmake/idi/CHANGELOG.md` (newest
first). `update.sh` prints the sections between the project's and the incoming version,
so list breaking changes and anything projects must do by hand under `### Manual steps`.

The guided update (`cmake/idi/tools/update.{sh,bat}` + `updater/update_workflow.cmake`)
stages and previews with the *project's* copy of `update_workflow.cmake`, applies through
the configure-time updater in folder mode, then runs `MODE=post` from the *new* copy. Keep
`MODE=stage` able to read old templates (it falls back to the ≤ 6.3.2 managed paths).

## Changing the component template

`cmake/idi/templates/template_component/` is copied with `configure_file(@ONLY)`:
use `@__idi_new_component_name@`, `@PROJECT_NAME@`, `@__idi_namespace@`,
`@__idi_c_caps_namespace@` in contents and `__idi__component` in file names.
Keep `${...}` for values resolved at configure time of the generated component.
Test with `-DTEMPLATE_PROJECT_DO_TEMPLATE_COMPONENT_TEST=1` (or the unprefixed
`-DDO_TEMPLATE_COMPONENT_TEST=1`; builds `src/unit_test_component`).

## Testing a change

```sh
for t in exe static shared; do
  cmake -S . -B build-$t -DIDICMAKE_PLATFORM_CONFIG=$PWD/platform-config.$t.cmake -DDO_TEMPLATE_COMPONENT_TEST=1 \
        -DTEMPLATE_PROJECT_BUILD_DEMOS=1 && cmake --build build-$t && ctest --test-dir build-$t -C Debug
done
```
A relative platform config path is tried against the cwd, the build dir, then the source dir. If
configure fails before the platform config loads, the `unit_test_component` scaffold is written
with an empty project name (`include/` without the `<proj>` folder): delete `src/unit_test_component/`
before re-running. A HEADER_ONLY component is not covered by the matrix; when touching header-only or
test code, add one (with an `EXCLUDE_CORE` `idi_component_test_public`) in a scratch copy and build shared.

Lint the template's own code (the scaffold output too, so components generated in
projects start clean):
```sh
cmake/idi/tools/lint.sh --clang-version 21 -- -DDO_TEMPLATE_COMPONENT_TEST=1 "-DIDICMAKE_LINT_EXCLUDES=*.out.*;src/base/*"
```
Coverage and docs: `cmake/idi/tools/coverage.sh`, `cmake/idi/tools/docs.sh` (exe and shared configs).

Dependency function: `cmake -P cmake/idi/tests/local_dependencies.cmake` (local git repos, no network).

Settings list: `cmake -P cmake/idi/tests/settings.cmake` (no compiler). Run it after adding or renaming any
`IDI_*` / `IDICMAKE_*` variable, cache entry, build target or tool script. `cmake/idi/tools/help.sh` shows the result.

Subproject test (no CI job yet, so run it by hand for anything touching configure, targets, options or
dependencies):
1. Copy the working tree as a git repository, with no root `build*` folders, `lib/*-party/*` or `.git`. Exclude
   `/build*` anchored at the root, since an unanchored `build*` also drops `cmake/idi/scripts/build-info.cmake`.
   Use a static or shared platform config in the copy.
2. Build two consumers of it:
   - a plain CMake project: `add_subdirectory(<copy> mylib)` and link `template_project`;
   - a second copy with a different `IDICMAKE_PROJECT_NAME`, whose `lib/libraries.cmake` has
     `idi_add_first_party_dependency(template_project <copy path> <tag>)`.
3. Both must configure and build without warnings from the child. In the IDI consumer, the child's dependencies
   must land in the consumer's `lib/`.

Updater test: copy an older checkout (or a derived project) somewhere as a git repo, then
`cmake -S <copy> -B <copy>/build -DDO_FRAMEWORK_UPDATE=ON -DFRAMEWORK_UPDATE_MODE=folder -DFRAMEWORK_UPDATE_FOLDER_LOC=$PWD`,
re-run cmake, build, ctest. For the guided flow, run `<copy>/cmake/idi/tools/update.sh --folder <newer template copy>`
(`--check`, then a full run with `-y --commit`).

## Keep this skill in sync

This skill ships with the framework, so it must describe the same version. In the
same commit as a framework change, update:
- `reference/functions.md` for any added/changed `idi_*` function, keyword, or default;
- `reference/build-install.md` for options, generated headers, install rules;
- `reference/layout.md` for hooks, template-component layout;
- the ownership table in `SKILL.md` and the list above if updater-managed paths change;
- `cmake/idi/settings.cmake` for any user-facing setting, action, build target or tool script: an
  `idi_setting()` / `idi_help_entry()` entry (internal names: `idi_setting_internal()`). Declare cache entries
  with `idi_declare_setting()` instead of `set(... CACHE ...)`/`option()`, so type, docstring and default live
  in the list; never `FORCE` them, and keep unprefixed names out of a consumer's cache;
- README.md.

`cmake -P cmake/idi/tests/settings.cmake` checks the list against the code and the skill docs.

Quick check that every public function is documented:
```sh
grep -rhoE "^(function|macro)\((idi_[a-z_]+|target_code_coverage|add_code_coverage_all_targets)" cmake/idi \
  | sed -E 's/.*\(//' | sort -u | while read f; do grep -q "$f" .claude/skills/idi-cmake/reference/functions.md || echo "undocumented: $f"; done
```

## Rules learned the hard way

- Never put `#pragma once` in a header whose content is the same in every derived project
  (a forwarding header, or anything without the project name or namespace in it). GCC treats
  `#pragma once` files with identical content, size and mtime second as one file, and the
  updater writes every project's copy in the same second. Either leave the guard out (when the
  file only includes a guarded, project-unique header) or make the content project-specific by
  configuring it. Fixed for the base forwarding headers in 6.3.2.
- Code that runs in a component's directory scope (`tests/tests.cmake`, the component's
  `CMakeLists.txt`) cannot see variables set inside `idi_component_setup` (a function). Pass the
  component name instead, or set the variable in the `idi_component*` macro.

## Known issues (as of framework 6.8.0)

Add framework bugs found while working here, and remove them in the commit that fixes them.

- The `.bat` wrappers in `cmake/idi/tools/` (except `help.bat`, run on Windows 11 with MSVC in 6.8.0) and
  `new_component.bat` have not been run on Windows yet (written to mirror the `.sh` versions, which are tested
  on Linux).
- A plain CMake consumer that adds **two** IDI projects side by side (`add_subdirectory(a)` +
  `add_subdirectory(b)`) fails to configure at the second project's Catch2: the dependency name is de-duplicated
  build-wide, but the second project still calls `add_subdirectory` for it (6.6.0: its `lib/third-party/Catch2` was
  never cloned; with the 6.7.0 sync code: `_deps/catch2` is already used). One IDI project under a plain consumer,
  and any nesting under an IDI consumer, work.
