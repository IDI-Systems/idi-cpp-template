#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# The list of every user-facing setting, action, build target and tool script of the framework.
#
# Read by:
#   - the framework at configure time: the docstrings and defaults of the cache entries it declares
#     (idi_declare_setting() in functions/idi_settings.cmake);
#   - cmake/idi/tools/help.cmake (help.sh / help.bat / the idi-help target), which prints it;
#   - cmake/idi/tests/settings.cmake, which fails when cmake/idi uses an IDI_* / IDICMAKE_* name that
#     is neither listed here nor matched by an idi_setting_internal() pattern, or when a listed setting
#     is missing from the skill docs.
#
# Safe in script mode and safe to load more than once, from more than one framework copy: entries are
# keyed by name and the first one recorded wins. It only records data; it declares nothing.
#
# idi_setting(<name> GROUP <group> KIND <kind> [TYPE <type>] [DEFAULT <value>] DOC <text>)
#   <name>   The variable. "<P>_X" is a per-project option (<P> = upper-case IDICMAKE_PROJECT_NAME);
#            "X_<NAME>" stands for a family of variables.
#   KIND     CACHE    cache entry: pass with -D<name>=<value>, it stays in CMakeCache.txt
#            PROJECT  per-project cache entry <P>_X (each nested IDI project has its own)
#            VARIABLE plain variable: set it in a platform file or hook (or pass it with -D)
#            ACTION   one-shot -D<name>=...: the framework acts on it and clears it
#            ENV      environment variable read by a tool script
#            READONLY set by the framework; read it in hooks and project cmake code
#   TYPE     BOOL, STRING, PATH, FILEPATH or LIST (display only, except for CACHE/PROJECT entries the
#            framework declares, where it is the cache type)
#   DEFAULT  The default value. For entries the framework declares it is the value used.
#

include_guard(GLOBAL)

# The recorder functions. Every framework copy defines the same ones; redefining them is harmless.
function(idi_setting_group id title)
    get_property(_groups GLOBAL PROPERTY IDICMAKE_SETTING_GROUPS)
    if(NOT id IN_LIST _groups)
        set_property(GLOBAL APPEND PROPERTY IDICMAKE_SETTING_GROUPS "${id}")
        set_property(GLOBAL PROPERTY "IDICMAKE_SETTING_GROUP_TITLE_${id}" "${title}")
    endif()
endfunction()

function(idi_setting name)
    # Parsed by hand: cmake_parse_arguments warns about DEFAULT "" under some policy settings.
    set(_key "")
    foreach(_f GROUP KIND TYPE DEFAULT DOC)
        set(_s_${_f} "")
    endforeach()
    # By index, not IN LISTS ARGN: a ';' in a DOC or DEFAULT stays part of that value.
    math(EXPR _last "${ARGC} - 1")
    foreach(_i RANGE 1 ${_last})
        string(CONCAT _a "${ARGV${_i}}")
        if(_key STREQUAL "" AND _a MATCHES "^(GROUP|KIND|TYPE|DEFAULT|DOC)$")
            set(_key "${_a}")
        elseif(NOT _key STREQUAL "")
            string(CONCAT _s_${_key} "${_a}") # not set(): it would read CACHE as its keyword
            set(_key "")
        endif()
    endforeach()
    get_property(_known GLOBAL PROPERTY "IDICMAKE_SETTING_KIND_${name}" SET)
    if(_known)
        return()
    endif()
    set_property(GLOBAL APPEND PROPERTY IDICMAKE_SETTINGS "${name}")
    foreach(_f GROUP KIND TYPE DEFAULT DOC)
        set_property(GLOBAL PROPERTY "IDICMAKE_SETTING_${_f}_${name}" "${_s_${_f}}")
    endforeach()
endfunction()

# Names (or globs) the framework uses internally. Not user settings; listed so the check passes.
function(idi_setting_internal)
    set_property(GLOBAL APPEND PROPERTY IDICMAKE_SETTINGS_INTERNAL ${ARGN})
endfunction()

# idi_help_entry(TARGET|TOOL <name> <doc>): build targets and tool scripts shown by the help.
function(idi_help_entry kind name doc)
    get_property(_known GLOBAL PROPERTY "IDICMAKE_HELP_${kind}_DOC_${name}" SET)
    if(NOT _known)
        set_property(GLOBAL APPEND PROPERTY "IDICMAKE_HELP_${kind}S" "${name}")
        set_property(GLOBAL PROPERTY "IDICMAKE_HELP_${kind}_DOC_${name}" "${doc}")
    endif()
endfunction()

# ------------------------------------------------------------------------------------------------
idi_setting_group(build "Build type and platform (platform-config*.cmake, version.cmake, platform-compile-options.cmake)")

idi_setting(IDICMAKE_PLATFORM_CONFIG GROUP build KIND CACHE TYPE FILEPATH DEFAULT "platform-config.cmake"
    DOC "Platform config file to load instead of platform-config.cmake (top-level project only; not kept in the cache). A relative path is tried against the current directory, the build directory, then the source directory. The template ships platform-config.{exe,static,shared}.cmake.")
idi_setting(IDICMAKE_DEFAULT_BUILD_TYPE GROUP build KIND VARIABLE TYPE STRING DEFAULT "Release (Debug with IDICMAKE_SANITIZERS)"
    DOC "CMAKE_BUILD_TYPE to use when none is given (top-level builds with a single-config generator only). Set in platform-options.cmake; empty = leave CMAKE_BUILD_TYPE alone.")
idi_setting(IDICMAKE_PROJECT_NAME GROUP build KIND VARIABLE TYPE STRING
    DOC "Project name, set in platform-config.cmake: the target name, header folder and <P> option prefix.")
idi_setting(IDICMAKE_VENDOR_NAMESPACE GROUP build KIND VARIABLE TYPE STRING
    DOC "Vendor C++ namespace (vendor::app) and C macro prefix, set in platform-config.cmake.")
idi_setting(IDICMAKE_APP_NAMESPACE GROUP build KIND VARIABLE TYPE STRING
    DOC "Application namespace inside the vendor namespace (empty = vendor namespace only), set in platform-config.cmake.")
idi_setting(IDICMAKE_IS_LIBRARY GROUP build KIND VARIABLE TYPE BOOL
    DOC "Build a library instead of an executable, set in platform-config.cmake.")
idi_setting(IDICMAKE_IS_SHARED GROUP build KIND VARIABLE TYPE BOOL
    DOC "Build a shared library (needs IDICMAKE_IS_LIBRARY), set in platform-config.cmake.")
idi_setting(IDICMAKE_PROJECT_VERSION_MAJOR GROUP build KIND VARIABLE TYPE STRING
    DOC "Project version, set in the root version.cmake together with IDICMAKE_PROJECT_VERSION_MINOR and _PATCH.")
idi_setting(IDICMAKE_PROJECT_VERSION_MINOR GROUP build KIND VARIABLE TYPE STRING
    DOC "Project minor version (root version.cmake).")
idi_setting(IDICMAKE_PROJECT_VERSION_PATCH GROUP build KIND VARIABLE TYPE STRING
    DOC "Project patch version (root version.cmake).")
idi_setting(IDICMAKE_GNU_PRIVATE_COMPILE_OPTIONS GROUP build KIND VARIABLE TYPE LIST
    DOC "GCC/Clang compile options for every framework target (platform-compile-options.cmake).")
idi_setting(IDICMAKE_MSVC_PRIVATE_COMPILE_OPTIONS GROUP build KIND VARIABLE TYPE LIST
    DOC "MSVC compile options for every framework target (platform-compile-options.cmake).")
idi_setting(IDICMAKE_MSVC_PRIVATE_COMPILE_DEFINITIONS GROUP build KIND VARIABLE TYPE LIST
    DOC "MSVC compile definitions for every framework target (platform-compile-options.cmake).")
idi_setting(IDICMAKE_PRIVATE_COMPILE_FEATURES GROUP build KIND VARIABLE TYPE LIST
    DOC "Compile features (e.g. cxx_std_20) for every framework target (platform-compile-options.cmake).")

# ------------------------------------------------------------------------------------------------
idi_setting_group(project "Per-project options (<P> = upper-case project name; each nested IDI project has its own)")

idi_setting("<P>_BUILD_TESTS" GROUP project KIND PROJECT TYPE BOOL DEFAULT "1 (0 as a subproject)"
    DOC "Build the component unit tests (run them with ctest).")
idi_setting("<P>_BUILD_DEMOS" GROUP project KIND PROJECT TYPE BOOL DEFAULT "1 (0 as a subproject)"
    DOC "Build the demo applications in demo/.")
idi_setting("<P>_BUILD_DOCS" GROUP project KIND PROJECT TYPE BOOL DEFAULT "1 (0 as a subproject)"
    DOC "Add the 'docs' target (Doxygen API documentation) when Doxygen is found.")
idi_setting("<P>_USE_GIT_VERSIONING" GROUP project KIND PROJECT TYPE BOOL DEFAULT 1
    DOC "Put the git hash, branch and dirty state into the build info.")
idi_setting("<P>_USE_BUILD_TIMESTAMPS" GROUP project KIND PROJECT TYPE BOOL DEFAULT 0
    DOC "Put the build time into the build info. Off by default: it rebuilds the base component on every build.")
idi_setting("<P>_FORCE_PIC" GROUP project KIND PROJECT TYPE BOOL DEFAULT 0
    DOC "Build position independent code, for a static library linked into a shared library.")
idi_setting("<P>_GENERATE_UMBRELLA_HEADER" GROUP project KIND PROJECT TYPE BOOL DEFAULT 1
    DOC "Shared builds: generate <proj>/<proj>.h including every public header.")
idi_setting("<P>_CI_GIT_BRANCH_NAME" GROUP project KIND PROJECT TYPE STRING DEFAULT ""
    DOC "Branch name for the build info. Empty: ask git, which says HEAD on a detached CI checkout.")
idi_setting("<P>_DO_TEMPLATE_COMPONENT_TEST" GROUP project KIND PROJECT TYPE BOOL DEFAULT 0
    DOC "Scaffold and build a throwaway src/unit_test_component from the component template (template CI).")

# ------------------------------------------------------------------------------------------------
idi_setting_group(dependencies "Dependencies (lib/libraries.cmake)")

idi_setting(IDI_SYNC_DEPENDENCIES GROUP dependencies KIND CACHE TYPE BOOL DEFAULT OFF
    DOC "Bring first-party clones in lib/ to the tag, commit or branch the configuration names (third-party ones always are). Stops instead of losing local work. Stays in the cache: turn it OFF again afterwards.")
idi_setting("FETCHCONTENT_SOURCE_DIR_<NAME>" GROUP dependencies KIND CACHE TYPE PATH
    DOC "CMake's own variable (<NAME> upper-case): use a local folder for dependency <name> instead of cloning it. No checks, sync or clone.")

# ------------------------------------------------------------------------------------------------
idi_setting_group(lint "Lint (format/tidy targets, cmake/idi/tools/lint.sh)")

idi_setting(IDICMAKE_CLANG_TOOLS_VERSION GROUP lint KIND CACHE TYPE STRING DEFAULT ""
    DOC "LLVM major version of clang-format/clang-tidy for the lint targets (empty = newest found).")
idi_setting(IDICMAKE_LINT_DEMOS GROUP lint KIND CACHE TYPE BOOL DEFAULT OFF
    DOC "Also lint the demo/ folder (format and tidy targets, lint scripts).")
idi_setting(IDICMAKE_LINT_BEAUTIFY_CHECK GROUP lint KIND CACHE TYPE BOOL DEFAULT OFF
    DOC "Fail format-check, lint and the pre-commit hook when beautify (cmake/idi/tools/beautify.py) would add blank lines.")
idi_setting(IDICMAKE_LINT_BEAUTIFY_MIN_SCORE GROUP lint KIND CACHE TYPE STRING DEFAULT "40"
    DOC "beautify only changes functions whose density score (0-100) is at least this; 0 = every function.")
idi_setting(IDICMAKE_WARN_GIT_HOOKS GROUP lint KIND CACHE TYPE BOOL DEFAULT ON
    DOC "Warn at the end of configuration when the pre-commit hook (install-git-hooks target) is not installed in this clone.")
idi_setting(IDICMAKE_LINT_DIRS GROUP lint KIND VARIABLE TYPE LIST DEFAULT "src"
    DOC "Project-relative folders to lint. Set in cmake-hooks/post-options.cmake.")
idi_setting(IDICMAKE_LINT_EXCLUDES GROUP lint KIND VARIABLE TYPE LIST DEFAULT "*.out.*;src/base/*;src/unit_test_component/*"
    DOC "Project-relative globs to skip.")
idi_setting(IDICMAKE_LINT_EXTENSIONS GROUP lint KIND VARIABLE TYPE LIST DEFAULT "c;cc;cpp;cxx;h;hh;hpp;hxx;inl;ipp"
    DOC "File extensions to lint.")
idi_setting(IDICMAKE_LINT_TIDY_GATE_CHECKS GROUP lint KIND VARIABLE TYPE LIST
    DOC "clang-tidy checks the 'tidy' target enforces (naming via .clang-tidy CheckOptions, bug and performance checks).")
idi_setting(IDICMAKE_CLANG_FORMAT_EXE GROUP lint KIND CACHE TYPE FILEPATH
    DOC "clang-format found for the lint targets; set it to use another one.")
idi_setting(IDICMAKE_CLANG_TIDY_EXE GROUP lint KIND CACHE TYPE FILEPATH
    DOC "clang-tidy found for the lint targets; set it to use another one.")
idi_setting(IDICMAKE_RUN_CLANG_TIDY GROUP lint KIND CACHE TYPE FILEPATH
    DOC "run-clang-tidy found for the lint targets (runs clang-tidy in parallel).")
idi_setting(IDI_LINT_BUILD_DIR GROUP lint KIND ENV TYPE PATH DEFAULT "build"
    DOC "Build folder the pre-commit hook (cmake/idi/tools/pre-commit) takes compile_commands.json and settings from.")
idi_setting(IDI_BEAUTIFY_PYTHON GROUP lint KIND ENV TYPE FILEPATH
    DOC "Python with beautify's packages (tree-sitter); checked before <build>/idi-beautify-venv and python3 on PATH.")

# ------------------------------------------------------------------------------------------------
idi_setting_group(coverage "Code coverage (GCC/Clang; cmake/idi/tools/coverage.sh)")

idi_setting(CODE_COVERAGE GROUP coverage KIND VARIABLE TYPE BOOL DEFAULT OFF
    DOC "Coverage build: instruments the code, forces Debug and adds the ccov-* targets. Not an option() on purpose; pass -DCODE_COVERAGE=ON in its own build folder (it then stays in that folder's cache).")
idi_setting(IDICMAKE_COVERAGE_FAIL_UNDER GROUP coverage KIND VARIABLE TYPE STRING
    DOC "Fail ccov-all / ccov-all-xml when line coverage is below this percent.")
idi_setting(IDICMAKE_COVERAGE_CTEST_ARGS GROUP coverage KIND VARIABLE TYPE LIST
    DOC "Extra ctest arguments for the coverage run (e.g. --timeout;120).")
idi_setting(IDICMAKE_LLVM_COV_PATH GROUP coverage KIND CACHE TYPE FILEPATH
    DOC "llvm-cov found for Clang coverage builds.")

# ------------------------------------------------------------------------------------------------
idi_setting_group(docs "API documentation (Doxygen; 'docs' target, cmake/idi/tools/docs.sh)")

idi_setting(IDICMAKE_DOCS_THEME GROUP docs KIND CACHE TYPE BOOL DEFAULT ON
    DOC "Theme the docs target with doxygen-awesome-css (downloaded at docs build time).")
idi_setting(IDICMAKE_DOCS_OUTPUT_DIR GROUP docs KIND VARIABLE TYPE PATH DEFAULT "<build>/docs"
    DOC "Docs output folder (HTML in <dir>/html).")
idi_setting(IDICMAKE_DOCS_BRIEF GROUP docs KIND VARIABLE TYPE STRING
    DOC "One-line project description shown under the title.")
idi_setting(IDICMAKE_DOCS_INPUTS GROUP docs KIND VARIABLE TYPE LIST
    DOC "Extra files and folders to document.")
idi_setting("DOXYGEN_<KEY>" GROUP docs KIND VARIABLE TYPE STRING
    DOC "Any Doxyfile key; set in a hook, it wins over the framework's defaults.")

# ------------------------------------------------------------------------------------------------
idi_setting_group(sanitizers "Sanitizers")

idi_setting(IDICMAKE_SANITIZERS GROUP sanitizers KIND CACHE TYPE STRING DEFAULT ""
    DOC "Sanitizers for every target: address, undefined, leak, thread (a list; empty = none). Top-level builds only. Use thread in its own build folder; MSVC supports only address.")

# ------------------------------------------------------------------------------------------------
idi_setting_group(update "Framework update (prefer cmake/idi/tools/update.sh)")

idi_setting(DO_FRAMEWORK_UPDATE GROUP update KIND ACTION TYPE BOOL
    DOC "Update the framework while configuring, then stop; configure again afterwards. Source from FRAMEWORK_UPDATE_MODE.")
idi_setting(FRAMEWORK_UPDATE_MODE GROUP update KIND ACTION TYPE STRING DEFAULT "url"
    DOC "Where the update comes from: url, file or folder.")
idi_setting(FRAMEWORK_UPDATE_URL GROUP update KIND ACTION TYPE STRING
    DOC "Archive URL for FRAMEWORK_UPDATE_MODE=url (default: the template repository's master).")
idi_setting(FRAMEWORK_UPDATE_FILE_LOC GROUP update KIND ACTION TYPE FILEPATH
    DOC "Archive for FRAMEWORK_UPDATE_MODE=file.")
idi_setting(FRAMEWORK_UPDATE_FOLDER_LOC GROUP update KIND ACTION TYPE PATH
    DOC "Template checkout for FRAMEWORK_UPDATE_MODE=folder.")
idi_setting(FRAMEWORK_UPDATE_FORCE GROUP update KIND ACTION TYPE BOOL
    DOC "Update even when the incoming framework is not newer.")
idi_setting(IDI_TEMPLATE_UPDATE_URL GROUP update KIND ENV TYPE STRING
    DOC "update.sh / update.bat: archive URL to update from ({ref} is replaced by --ref) instead of the GitHub template repository.")

# ------------------------------------------------------------------------------------------------
idi_setting_group(scaffolding "Scaffolding")

idi_setting(NEW_COMPONENT_NAME GROUP scaffolding KIND ACTION TYPE STRING
    DOC "Create src/<name>/ from the component template (overwrites without asking; ./new_component.sh <name> checks first). Then add it to src/components.cmake.")
idi_setting(DO_TEMPLATE_COMPONENT_TEST GROUP scaffolding KIND VARIABLE TYPE BOOL DEFAULT OFF
    DOC "Same as <P>_DO_TEMPLATE_COMPONENT_TEST, without the project prefix.")

# ------------------------------------------------------------------------------------------------
idi_setting_group(readonly "Set by the framework (read them in hooks and project cmake code)")

idi_setting(IDICMAKE_IS_SUBDIRECTORY GROUP readonly KIND READONLY TYPE BOOL
    DOC "True when this project was added with add_subdirectory() by another project.")
idi_setting(IDICMAKE_PREFIX GROUP readonly KIND READONLY TYPE STRING
    DOC "<P>: the upper-case project name, the prefix of the per-project options.")
idi_setting(IDICMAKE_CORE GROUP readonly KIND READONLY TYPE STRING
    DOC "Name of the core static library target every component links into.")
idi_setting(IDICMAKE_BUILD_TESTS GROUP readonly KIND READONLY TYPE BOOL
    DOC "Value of <P>_BUILD_TESTS (the other <P>_ options are mirrored the same way: IDICMAKE_BUILD_DEMOS, _BUILD_DOCS, _USE_GIT_VERSIONING, _USE_BUILD_TIMESTAMPS, _DO_TEMPLATE_COMPONENT_TEST, _CI_GIT_BRANCH_NAME, _FORCE_PIC, _GENERATE_UMBRELLA_HEADER).")
idi_setting(IDICMAKE_BUILD_DEMOS GROUP readonly KIND READONLY TYPE BOOL DOC "Value of <P>_BUILD_DEMOS.")
idi_setting(IDICMAKE_BUILD_DOCS GROUP readonly KIND READONLY TYPE BOOL DOC "Value of <P>_BUILD_DOCS.")
idi_setting(IDICMAKE_USE_GIT_VERSIONING GROUP readonly KIND READONLY TYPE BOOL DOC "Value of <P>_USE_GIT_VERSIONING.")
idi_setting(IDICMAKE_USE_BUILD_TIMESTAMPS GROUP readonly KIND READONLY TYPE BOOL DOC "Value of <P>_USE_BUILD_TIMESTAMPS.")
idi_setting(IDICMAKE_DO_TEMPLATE_COMPONENT_TEST GROUP readonly KIND READONLY TYPE BOOL DOC "Value of <P>_DO_TEMPLATE_COMPONENT_TEST.")
idi_setting(IDICMAKE_CI_GIT_BRANCH_NAME GROUP readonly KIND READONLY TYPE STRING DOC "Value of <P>_CI_GIT_BRANCH_NAME.")
idi_setting(IDICMAKE_FORCE_PIC GROUP readonly KIND READONLY TYPE BOOL DOC "Value of <P>_FORCE_PIC.")
idi_setting(IDICMAKE_GENERATE_UMBRELLA_HEADER GROUP readonly KIND READONLY TYPE BOOL DOC "Value of <P>_GENERATE_UMBRELLA_HEADER.")
idi_setting(IDICMAKE_IS_DYNAMIC GROUP readonly KIND READONLY TYPE BOOL DOC "Old name of IDICMAKE_IS_SHARED.")
idi_setting(IDICMAKE_EXTERNAL_LIB_DIR GROUP readonly KIND READONLY TYPE PATH
    DOC "Folder first-party dependencies are cloned into (the top-level IDI project's lib/first-party).")
idi_setting(IDICMAKE_EXTERNAL_THIRD_PARTY_LIB_DIR GROUP readonly KIND READONLY TYPE PATH
    DOC "Folder third-party dependencies are cloned into (the top-level IDI project's lib/third-party).")

# ------------------------------------------------------------------------------------------------
# Build targets. Build-wide ones exist in top-level builds only, and only if no other project made a
# target with that name first.
idi_help_entry(TARGET "idi-help" "Print this list with the build folder's current values.")
idi_help_entry(TARGET "format" "Reformat the project's sources with clang-format.")
idi_help_entry(TARGET "format-check" "Check formatting; fails on any difference.")
idi_help_entry(TARGET "tidy" "clang-tidy with the gate checks; fails on any warning.")
idi_help_entry(TARGET "tidy-report" "clang-tidy with every .clang-tidy check; report only, never fails.")
idi_help_entry(TARGET "lint" "format-check + tidy.")
idi_help_entry(TARGET "beautify" "One-off blank-line fix: clang-format, beautify (dense functions only), clang-format.")
idi_help_entry(TARGET "beautify-report" "Density score per function, file and folder; JSON in <build>/beautify-report.json. Never fails.")
idi_help_entry(TARGET "beautify-setup" "Install beautify's Python packages into <build>/idi-beautify-venv.")
idi_help_entry(TARGET "install-git-hooks" "Install the lint pre-commit hook into .git/hooks.")
idi_help_entry(TARGET "docs" "Doxygen API docs in <build>/docs/html (<P>_BUILD_DOCS on, Doxygen found).")
idi_help_entry(TARGET "ccov-all" "CODE_COVERAGE=ON builds: run every test, HTML + XML coverage report.")
idi_help_entry(TARGET "ccov-all-xml" "CODE_COVERAGE=ON builds: XML coverage report only (gcovr).")
idi_help_entry(TARGET "ccov-clean" "CODE_COVERAGE=ON builds: reset the coverage counters.")

# Tool scripts (each has a .bat twin for Windows and --help).
idi_help_entry(TOOL "cmake/idi/tools/help.sh" "This list; --build-dir DIR adds that build's values, words filter it.")
idi_help_entry(TOOL "cmake/idi/tools/lint.sh" "clang-format check + clang-tidy gate (--fix --format-only reformats; --beautify / --beautify-report for blank lines).")
idi_help_entry(TOOL "cmake/idi/tools/coverage.sh" "Coverage build, test run and HTML report (--fail-under N).")
idi_help_entry(TOOL "cmake/idi/tools/docs.sh" "Doxygen API docs (--open).")
idi_help_entry(TOOL "cmake/idi/tools/update.sh" "Guided framework update (--check previews).")
idi_help_entry(TOOL "./new_component.sh <name>" "Create the component src/<name>/.")

# ------------------------------------------------------------------------------------------------
# Internal names: not settings. Globs are matched against whole names.
idi_setting_internal(
    # framework and updater versions, required CMakeLists.txt versions
    "IDICMAKE_CPP_*" "IDICMAKE_*_CML_V" "IDICMAKE_*_REQ_CML_V"
    # framework state
    IDICMAKE_TEMPLATE_LOADED IDICMAKE_DID_UPDATE IDICMAKE_PREFIX_UPPER IDICMAKE_MAIN_TARGET IDICMAKE_SHARED_NAME
    IDICMAKE_TOP_LEVEL_CMAKE_DEPENDENCY_SUPPORT IDICMAKE_DEP_NAME_LIST IDICMAKE_DEP_NAME_LIST_CLEARED
    "IDICMAKE_DEP_SOURCE_DIR_*"
    IDICMAKE_UPDATER_MANAGED_DIRS IDICMAKE_UPDATER_MANAGED_FILES
    # global properties
    IDICMAKE_PUBLIC_INCLUDE_DIRS IDICMAKE_PUBLIC_HEADER_RELPATHS IDICMAKE_DOC_INPUT_DIRS
    IDICMAKE_COVERAGE_TARGETS IDICMAKE_COVERAGE_EXCLUDES "IDICMAKE_SETTING*" "IDICMAKE_HELP_*"
    # lint: IDICMAKE_LINT_${name} in generated scripts
    IDICMAKE_LINT_
    # dependency function internals
    "IDI_DEP_*" "IDI_REPO_*" "IDI_GET_REPO_*" "IDI_DO_*" "IDI_DOWNLOAD_ONLY" "IDI_STARTS_WITH_*" "IDI_TEST_*"
    # update workflow internals; IDI_PROJECT_NAME is the pre-4.0 name of IDICMAKE_PROJECT_NAME
    IDI_UPDATE_REEXEC IDI_UPDATE_ROOT IDI_PROJECT_NAME IDI_PROJECT_VERSION_MAJOR
    # <P>_ variables the framework sets (version numbers)
    "<P>_VERSION_*"
)
