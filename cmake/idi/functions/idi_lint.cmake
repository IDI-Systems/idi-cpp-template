#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Lint support: clang-format, beautify and clang-tidy targets for the project's own sources.
#
# Targets (top-level builds only, each skipped if a target with that name already exists):
#   format             - clang-format every project file
#   format-check       - fail if any project file is not clang-formatted (or, with IDICMAKE_LINT_BEAUTIFY_CHECK ON,
#                        needs blank lines)
#   tidy               - clang-tidy with the gate checks (IDICMAKE_LINT_TIDY_GATE_CHECKS); fails on any warning
#   tidy-report        - clang-tidy with the full .clang-tidy check list; report only, never fails
#   lint               - format-check + tidy
#   install-git-hooks  - install cmake/idi/tools/pre-commit (format check of staged files)
#   beautify           - one-off fix: clang-format, beautify (blank lines in functions scoring at least
#                        IDICMAKE_LINT_BEAUTIFY_MIN_SCORE), then clang-format again on the files it changed
#   beautify-report    - score how dense (unparagraphed) each function, file and folder is; report only, never fails;
#                        JSON in <build>/beautify-report.json
#   beautify-setup     - create a Python venv in the build folder with the packages beautify needs
#
# Variables (set in cmake-hooks/post-options.cmake, or with -D):
#   IDICMAKE_CLANG_TOOLS_VERSION     - LLVM major version to use (e.g. 21). Empty: newest installed.
#   IDICMAKE_LINT_DIRS               - project-relative directories to lint (default: src)
#   IDICMAKE_LINT_DEMOS              - also lint demo/ (cache option, default OFF)
#   IDICMAKE_LINT_EXCLUDES           - project-relative globs to skip (default: *.out.*;src/base/*;src/unit_test_component/*)
#   IDICMAKE_LINT_EXTENSIONS         - file extensions to lint
#   IDICMAKE_LINT_TIDY_GATE_CHECKS   - clang-tidy checks enforced by 'tidy'
#   IDICMAKE_LINT_BEAUTIFY_CHECK     - also fail format-check / lint / the pre-commit hook when beautify would add
#                                      blank lines (cache option, default OFF)
#   IDICMAKE_LINT_BEAUTIFY_MIN_SCORE - beautify only touches functions scoring at least this (0-100, default 40;
#                                      0 = every function). Also the report's "dense" threshold.
#
# Beautify (cmake/idi/tools/beautify.py) adds the blank lines clang-format has no rule for: around control
# statements and after the declarations at the top of a function. It is meant to be run once on code that needs it
# (typically AI-written code), not on every commit: the score gate leaves hand-grouped code alone. It needs Python 3 with the packages pinned in
# cmake/idi/tools/beautify-requirements.txt; the beautify-setup target installs them into
# <build>/idi-beautify-venv. The lint script looks for a Python with the packages in $IDI_BEAUTIFY_PYTHON, that venv,
# the venvs in build-lint/ and build/, then the Python found here and python3 on PATH.
#
# The actual work happens in cmake/idi/scripts/lint.cmake, which the targets and the
# cmake/idi/tools/lint.{sh,bat} wrappers both run with the config file written here.
#

include_guard(GLOBAL)

set_property(GLOBAL PROPERTY _IDICMAKE_LINT_SCRIPT "${CMAKE_CURRENT_LIST_DIR}/../scripts/lint.cmake")
set_property(GLOBAL PROPERTY _IDICMAKE_TOOLS_DIR "${CMAKE_CURRENT_LIST_DIR}/../tools")

# Defaults. Set before the project's hooks run, so a hook can append or replace them.
if(NOT DEFINED IDICMAKE_LINT_DIRS)
    set(IDICMAKE_LINT_DIRS src)
endif()
if(NOT DEFINED IDICMAKE_LINT_EXCLUDES)
    set(IDICMAKE_LINT_EXCLUDES "*.out.*" "src/base/*" "src/unit_test_component/*")
endif()
if(NOT DEFINED IDICMAKE_LINT_EXTENSIONS)
    set(IDICMAKE_LINT_EXTENSIONS c cc cpp cxx h hh hpp hxx inl ipp)
endif()
if(NOT DEFINED IDICMAKE_LINT_TIDY_GATE_CHECKS)
    set(IDICMAKE_LINT_TIDY_GATE_CHECKS
        -*
        readability-identifier-naming
        readability-redundant-string-cstr
        readability-container-size-empty
        readability-simplify-boolean-expr
        bugprone-use-after-move
        bugprone-dangling-handle
        bugprone-move-forwarding-reference
        bugprone-string-constructor
        bugprone-unused-return-value
        performance-unnecessary-copy-initialization
        performance-move-const-arg
        performance-inefficient-string-concatenation
        modernize-use-override
        modernize-use-nullptr
        misc-unused-using-decls
    )
endif()
idi_declare_setting(IDICMAKE_LINT_DEMOS)
idi_declare_setting(IDICMAKE_LINT_BEAUTIFY_CHECK)
idi_declare_setting(IDICMAKE_LINT_BEAUTIFY_MIN_SCORE)
idi_declare_setting(IDICMAKE_CLANG_TOOLS_VERSION)

# Top-level builds export compile_commands.json so clang-tidy (and editors) can use it.
# Visual Studio generators ignore this; use Ninja for clang-tidy on Windows.
# Makefile and Ninja build folders get an empty CMAKE_EXPORT_COMPILE_COMMANDS cache entry from CMake itself, so test
# for an empty value, not for DEFINED: a folder configured before 6.4.0 would otherwise never write the database.
# An explicit OFF is kept.
if("${CMAKE_EXPORT_COMPILE_COMMANDS}" STREQUAL "" AND CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    set(CMAKE_EXPORT_COMPILE_COMMANDS ON CACHE BOOL "Write compile_commands.json (used by clang-tidy)" FORCE)
endif()

# ---------------------------------------------------------------------------
# Internal: find <tool>-<version> (or the newest versioned one), then the unversioned <tool>.
# ---------------------------------------------------------------------------
function(_idicmake_find_clang_tool OUT_VAR TOOL)
    set(_names "")
    if(IDICMAKE_CLANG_TOOLS_VERSION)
        list(APPEND _names "${TOOL}-${IDICMAKE_CLANG_TOOLS_VERSION}")
    else()
        foreach(_v RANGE 30 14 -1)
            list(APPEND _names "${TOOL}-${_v}")
        endforeach()
    endif()
    list(APPEND _names "${TOOL}")
    find_program(${OUT_VAR} NAMES ${_names} DOC "${TOOL} used by the lint targets")
endfunction()

function(_idicmake_tool_major OUT_VAR TOOL_PATH)
    set(${OUT_VAR} "" PARENT_SCOPE)
    if(TOOL_PATH)
        execute_process(COMMAND "${TOOL_PATH}" --version OUTPUT_VARIABLE _out ERROR_QUIET)
        string(REGEX MATCH "version ([0-9]+)" _m "${_out}")
        set(${OUT_VAR} "${CMAKE_MATCH_1}" PARENT_SCOPE)
    endif()
endfunction()

# Quote a value for writing into a generated .cmake file.
function(_idicmake_lint_quote OUT_VAR VALUE)
    set(${OUT_VAR} "[==[${VALUE}]==]" PARENT_SCOPE)
endfunction()

# ---------------------------------------------------------------------------
# idi_lint_setup() — schedules the lint targets for the end of configuration.
# Called by the framework from idi_src(); a no-op when this project is a subproject.
# ---------------------------------------------------------------------------
function(idi_lint_setup)
    if(IDICMAKE_IS_SUBDIRECTORY)
        return()
    endif()
    cmake_language(DEFER DIRECTORY ${CMAKE_SOURCE_DIR} CALL _idicmake_create_lint_targets)
endfunction()

function(_idicmake_create_lint_targets)
    # Re-search the tools when the requested version changes
    if(NOT "${IDICMAKE_CLANG_TOOLS_VERSION}" STREQUAL "${_IDICMAKE_LINT_TOOLS_VERSION_USED}")
        unset(IDICMAKE_CLANG_FORMAT_EXE CACHE)
        unset(IDICMAKE_CLANG_TIDY_EXE CACHE)
        unset(IDICMAKE_RUN_CLANG_TIDY CACHE)
        set(_IDICMAKE_LINT_TOOLS_VERSION_USED "${IDICMAKE_CLANG_TOOLS_VERSION}" CACHE INTERNAL "")
    endif()

    _idicmake_find_clang_tool(IDICMAKE_CLANG_FORMAT_EXE clang-format)
    _idicmake_find_clang_tool(IDICMAKE_CLANG_TIDY_EXE clang-tidy)
    _idicmake_tool_major(_format_major "${IDICMAKE_CLANG_FORMAT_EXE}")
    _idicmake_tool_major(_tidy_major "${IDICMAKE_CLANG_TIDY_EXE}")

    if(IDICMAKE_CLANG_TOOLS_VERSION)
        foreach(_pair "clang-format;${IDICMAKE_CLANG_FORMAT_EXE};${_format_major}" "clang-tidy;${IDICMAKE_CLANG_TIDY_EXE};${_tidy_major}")
            list(GET _pair 0 _name)
            list(GET _pair 1 _path)
            list(GET _pair 2 _major)
            if(_path AND NOT _major STREQUAL IDICMAKE_CLANG_TOOLS_VERSION)
                message(WARNING "[Lint] Requested ${_name} ${IDICMAKE_CLANG_TOOLS_VERSION} but found version '${_major}' (${_path}). "
                    "Different versions can format and diagnose differently from CI.")
            endif()
        endforeach()
    endif()

    # run-clang-tidy (parallel runner) is a Python script; it is optional.
    if(IDICMAKE_CLANG_TIDY_EXE)
        get_filename_component(_tidy_dir "${IDICMAKE_CLANG_TIDY_EXE}" DIRECTORY)
        get_filename_component(_tidy_real "${IDICMAKE_CLANG_TIDY_EXE}" REALPATH)
        get_filename_component(_tidy_real_dir "${_tidy_real}" DIRECTORY)
        find_program(IDICMAKE_RUN_CLANG_TIDY
            NAMES run-clang-tidy-${_tidy_major} run-clang-tidy-${_tidy_major}.py run-clang-tidy run-clang-tidy.py
            HINTS "${_tidy_real_dir}" "${_tidy_dir}" "${_tidy_real_dir}/../share/clang"
            DOC "run-clang-tidy used by the lint targets")
    endif()
    # Python runs run-clang-tidy and beautify
    find_package(Python3 COMPONENTS Interpreter QUIET)

    message(STATUS "[Lint] clang-format:   ${IDICMAKE_CLANG_FORMAT_EXE} (${_format_major})")
    message(STATUS "[Lint] clang-tidy:     ${IDICMAKE_CLANG_TIDY_EXE} (${_tidy_major})")
    message(STATUS "[Lint] run-clang-tidy: ${IDICMAKE_RUN_CLANG_TIDY}")
    message(STATUS "[Lint] demos linted:   ${IDICMAKE_LINT_DEMOS} (IDICMAKE_LINT_DEMOS)")
    message(STATUS "[Lint] beautify:       min score ${IDICMAKE_LINT_BEAUTIFY_MIN_SCORE} "
        "(IDICMAKE_LINT_BEAUTIFY_MIN_SCORE), in format-check: ${IDICMAKE_LINT_BEAUTIFY_CHECK} (IDICMAKE_LINT_BEAUTIFY_CHECK)")

    get_property(_script GLOBAL PROPERTY _IDICMAKE_LINT_SCRIPT)
    get_property(_tools_dir GLOBAL PROPERTY _IDICMAKE_TOOLS_DIR)
    get_filename_component(_tools_dir "${_tools_dir}" ABSOLUTE)

    set(_python "")
    if(Python3_Interpreter_FOUND)
        set(_python "${Python3_EXECUTABLE}")
    endif()

    # Write the config the lint script (and the wrappers / pre-commit hook) read.
    set(_config "${CMAKE_BINARY_DIR}/idi-lint-config.cmake")
    set(_content "# Generated by the IDI CMake framework (idi_lint.cmake). Do not edit.\n")
    foreach(_pair
            "LINT_SOURCE_DIR;${CMAKE_SOURCE_DIR}"
            "LINT_BUILD_DIR;${CMAKE_BINARY_DIR}"
            "LINT_CLANG_FORMAT;${IDICMAKE_CLANG_FORMAT_EXE}"
            "LINT_CLANG_TIDY;${IDICMAKE_CLANG_TIDY_EXE}"
            "LINT_CLANG_TIDY_MAJOR;${_tidy_major}"
            "LINT_RUN_CLANG_TIDY;${IDICMAKE_RUN_CLANG_TIDY}"
            "LINT_PYTHON;${_python}"
            "LINT_BEAUTIFY_CHECK;${IDICMAKE_LINT_BEAUTIFY_CHECK}"
            "LINT_BEAUTIFY_MIN_SCORE;${IDICMAKE_LINT_BEAUTIFY_MIN_SCORE}"
            "LINT_BEAUTIFY_VENV;${CMAKE_BINARY_DIR}/idi-beautify-venv")
        list(GET _pair 0 _key)
        list(LENGTH _pair _len)
        set(_value "")
        if(_len GREATER 1)
            list(GET _pair 1 _value)
        endif()
        if(_value MATCHES "-NOTFOUND$")
            set(_value "")
        endif()
        _idicmake_lint_quote(_q "${_value}")
        string(APPEND _content "set(${_key} ${_q})\n")
    endforeach()
    set(_lint_dirs ${IDICMAKE_LINT_DIRS})
    if(IDICMAKE_LINT_DEMOS AND NOT "demo" IN_LIST _lint_dirs)
        list(APPEND _lint_dirs demo)
    endif()
    _idicmake_lint_quote(_q "${_lint_dirs}")
    string(APPEND _content "set(LINT_DIRS ${_q})\n")
    foreach(_list_var EXCLUDES EXTENSIONS)
        _idicmake_lint_quote(_q "${IDICMAKE_LINT_${_list_var}}")
        string(APPEND _content "set(LINT_${_list_var} ${_q})\n")
    endforeach()
    list(JOIN IDICMAKE_LINT_TIDY_GATE_CHECKS "," _gate)
    _idicmake_lint_quote(_q "${_gate}")
    string(APPEND _content "set(LINT_GATE_CHECKS ${_q})\n")
    file(CONFIGURE OUTPUT "${_config}" CONTENT "${_content}" @ONLY)

    set(_run ${CMAKE_COMMAND} -DLINT_CONFIG=${_config})

    foreach(_name format format-check tidy tidy-report lint install-git-hooks beautify beautify-report beautify-setup)
        if(TARGET ${_name})
            message(STATUS "[Lint] A '${_name}' target already exists; the framework's '${_name}' target is not added "
                "(use cmake/idi/tools/lint.sh instead).")
        endif()
    endforeach()

    if(NOT TARGET format)
        add_custom_target(format
            COMMAND ${_run} -DMODE=format -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Formatting project sources with clang-format")
    endif()
    if(NOT TARGET format-check)
        add_custom_target(format-check
            COMMAND ${_run} -DMODE=format-check -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Checking the format of project sources")
    endif()
    if(NOT TARGET tidy)
        add_custom_target(tidy
            COMMAND ${_run} -DMODE=tidy -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Checking project sources with clang-tidy (gate checks)")
    endif()
    if(NOT TARGET tidy-report)
        add_custom_target(tidy-report
            COMMAND ${_run} -DMODE=tidy-report -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Reporting all .clang-tidy findings (advisory)")
    endif()
    if(NOT TARGET lint)
        add_custom_target(lint
            COMMAND ${_run} -DMODE=lint -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Running the format check and the clang-tidy gate")
    endif()
    if(NOT TARGET beautify)
        add_custom_target(beautify
            COMMAND ${_run} -DMODE=beautify -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Adding blank lines to dense functions (clang-format, beautify, clang-format)")
    endif()
    if(NOT TARGET beautify-report)
        add_custom_target(beautify-report
            COMMAND ${_run} -DMODE=beautify-report -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Scoring how dense the project's functions are (advisory)")
    endif()
    if(NOT TARGET beautify-setup)
        add_custom_target(beautify-setup
            COMMAND ${_run} -DMODE=beautify-setup -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} USES_TERMINAL VERBATIM
            COMMENT "Installing the Python packages beautify needs into ${CMAKE_BINARY_DIR}/idi-beautify-venv")
    endif()
    if(NOT TARGET install-git-hooks)
        add_custom_target(install-git-hooks
            COMMAND ${_run} -DMODE=install-hook "-DHOOK_SOURCE=${_tools_dir}/pre-commit" -P "${_script}"
            WORKING_DIRECTORY ${CMAKE_SOURCE_DIR} VERBATIM
            COMMENT "Installing the IDI pre-commit hook")
        set_property(GLOBAL PROPERTY _IDICMAKE_HAS_HOOK_TARGET TRUE)
    endif()
endfunction()
