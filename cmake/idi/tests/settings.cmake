#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Checks the settings list (cmake/idi/settings.cmake) against the framework:
#   - every IDI_* / IDICMAKE_* name in the template-owned cmake code and tool scripts is listed, or
#     matched by an idi_setting_internal() pattern;
#   - every ${IDICMAKE_PREFIX}_X the framework uses is listed as <P>_X (or internal);
#   - every idi_declare_setting(<name>) names a listed CACHE or PROJECT setting;
#   - every listed setting is described in the idi-cmake skill's docs;
#   - every tool script in cmake/idi/tools has a help entry, and the help script runs.
# Run with: cmake -P cmake/idi/tests/settings.cmake   (no compiler, no network)

cmake_minimum_required(VERSION 3.26)

set(ROOT "${CMAKE_CURRENT_LIST_DIR}/../../..")
cmake_path(NORMAL_PATH ROOT)
include("${ROOT}/cmake/idi/settings.cmake")

get_property(SETTINGS GLOBAL PROPERTY IDICMAKE_SETTINGS)
get_property(INTERNAL GLOBAL PROPERTY IDICMAKE_SETTINGS_INTERNAL)
set(ERRORS "")

macro(fail text)
    string(APPEND ERRORS "  ${text}\n")
endmacro()

# A glob or a "<X>" placeholder name as an anchored regex.
function(to_regex pattern out_var)
    string(REGEX REPLACE "([][.+?^$(){}|\\\\])" "\\\\\\1" _rx "${pattern}")
    string(REPLACE "*" ".*" _rx "${_rx}")
    # <NAME>, <KEY>: any name. <P> stays literal: tokens are written as <P>_X.
    string(REGEX REPLACE "<[A-Z][A-Z]+>" "[A-Za-z0-9_]+" _rx "${_rx}")
    set(${out_var} "^${_rx}$" PARENT_SCOPE)
endfunction()

set(KNOWN_REGEXES "")
foreach(_p IN LISTS SETTINGS INTERNAL)
    if(_p MATCHES "[*<]")
        to_regex("${_p}" _rx)
        list(APPEND KNOWN_REGEXES "${_rx}")
    endif()
endforeach()

function(is_known name out_var)
    if(name IN_LIST SETTINGS OR name IN_LIST INTERNAL)
        set(${out_var} TRUE PARENT_SCOPE)
        return()
    endif()
    foreach(_rx IN LISTS KNOWN_REGEXES)
        if(name MATCHES "${_rx}")
            set(${out_var} TRUE PARENT_SCOPE)
            return()
        endif()
    endforeach()
    set(${out_var} FALSE PARENT_SCOPE)
endfunction()

# --- Template-owned files --------------------------------------------------------------------------
file(GLOB_RECURSE FILES LIST_DIRECTORIES false RELATIVE "${ROOT}"
    "${ROOT}/cmake/idi/*.cmake" "${ROOT}/cmake/idi/*.in" "${ROOT}/cmake/idi/*.txt"
    "${ROOT}/cmake/idi/tools/*" "${ROOT}/src/base/*.cmake" "${ROOT}/src/base/CMakeLists.txt")
list(APPEND FILES CMakeLists.txt src/CMakeLists.txt)
list(FILTER FILES EXCLUDE REGEX "^cmake/idi/tests/")
list(REMOVE_DUPLICATES FILES)

set(TOKENS "")
set(PROJECT_OPTIONS "")
set(DECLARED "")
foreach(_f IN LISTS FILES)
    file(READ "${ROOT}/${_f}" _text)
    string(REPLACE ";" " " _text "\n${_text}")
    string(REGEX MATCHALL "[^A-Za-z0-9_](IDI|IDICMAKE)_[A-Z0-9_]+" _found "${_text}")
    foreach(_m IN LISTS _found)
        string(SUBSTRING "${_m}" 1 -1 _m)
        list(APPEND TOKENS "${_m}")
        set_property(GLOBAL APPEND PROPERTY "WHERE_${_m}" "${_f}")
    endforeach()
    string(REGEX MATCHALL "\\$\\{IDICMAKE_PREFIX\\}_[A-Z0-9_]+" _found "${_text}")
    foreach(_m IN LISTS _found)
        string(REPLACE "\${IDICMAKE_PREFIX}_" "<P>_" _m "${_m}")
        list(APPEND PROJECT_OPTIONS "${_m}")
        set_property(GLOBAL APPEND PROPERTY "WHERE_${_m}" "${_f}")
    endforeach()
    string(REGEX MATCHALL "idi_declare_setting\\(\"?[A-Za-z0-9_<>]+" _found "${_text}")
    foreach(_m IN LISTS _found)
        string(REGEX REPLACE "^idi_declare_setting\\(\"?" "" _m "${_m}")
        list(APPEND DECLARED "${_m}")
    endforeach()
endforeach()
list(REMOVE_DUPLICATES TOKENS)
list(REMOVE_DUPLICATES PROJECT_OPTIONS)
list(REMOVE_DUPLICATES DECLARED)

foreach(_t IN LISTS TOKENS PROJECT_OPTIONS)
    is_known("${_t}" _ok)
    if(NOT _ok)
        get_property(_where GLOBAL PROPERTY "WHERE_${_t}")
        list(REMOVE_DUPLICATES _where)
        list(JOIN _where ", " _where)
        fail("${_t} (${_where}) is not in cmake/idi/settings.cmake: add idi_setting() for a user setting, or idi_setting_internal()")
    endif()
endforeach()

foreach(_d IN LISTS DECLARED)
    # Only literal names; skips "<P>_${...}" loops and the usage comment.
    if(NOT _d MATCHES "^(<P>_)?[A-Z0-9_]*[A-Z0-9]$")
        continue()
    endif()
    get_property(_kind GLOBAL PROPERTY "IDICMAKE_SETTING_KIND_${_d}")
    if(NOT _kind MATCHES "^(CACHE|PROJECT)$")
        fail("idi_declare_setting(${_d}): not a CACHE or PROJECT setting in cmake/idi/settings.cmake")
    endif()
endforeach()

# --- Every listed setting has a group, a kind and docs ---------------------------------------------
get_property(GROUPS GLOBAL PROPERTY IDICMAKE_SETTING_GROUPS)
set(DOCS "")
foreach(_doc SKILL.md reference/build-install.md reference/functions.md reference/layout.md)
    if(EXISTS "${ROOT}/.claude/skills/idi-cmake/${_doc}")
        file(READ "${ROOT}/.claude/skills/idi-cmake/${_doc}" _text)
        string(APPEND DOCS "${_text}")
    endif()
endforeach()
if(DOCS STREQUAL "")
    fail("the idi-cmake skill docs were not found in .claude/skills/idi-cmake")
endif()
foreach(_s IN LISTS SETTINGS)
    get_property(_group GLOBAL PROPERTY "IDICMAKE_SETTING_GROUP_${_s}")
    get_property(_kind GLOBAL PROPERTY "IDICMAKE_SETTING_KIND_${_s}")
    get_property(_doc GLOBAL PROPERTY "IDICMAKE_SETTING_DOC_${_s}")
    if(NOT _group IN_LIST GROUPS)
        fail("${_s}: unknown GROUP '${_group}'")
    endif()
    if(NOT _kind MATCHES "^(CACHE|PROJECT|VARIABLE|ACTION|ENV|READONLY)$")
        fail("${_s}: unknown KIND '${_kind}'")
    endif()
    if(_doc STREQUAL "")
        fail("${_s}: no DOC")
    endif()
    if(NOT DOCS STREQUAL "")
        string(FIND "${DOCS}" "${_s}" _pos)
        if(_pos EQUAL -1)
            fail("${_s} is not mentioned in the idi-cmake skill (SKILL.md or reference/*.md)")
        endif()
    endif()
endforeach()

# --- Tools ---------------------------------------------------------------------------------------------
get_property(TOOLS GLOBAL PROPERTY IDICMAKE_HELP_TOOLS)
file(GLOB _scripts RELATIVE "${ROOT}" "${ROOT}/cmake/idi/tools/*.sh")
foreach(_s IN LISTS _scripts)
    if(NOT _s IN_LIST TOOLS)
        fail("${_s} has no idi_help_entry(TOOL ...) in cmake/idi/settings.cmake")
    endif()
endforeach()
foreach(_t IN LISTS TOOLS)
    string(REGEX REPLACE " .*" "" _path "${_t}")
    if(NOT EXISTS "${ROOT}/${_path}")
        fail("help entry ${_t}: ${_path} does not exist")
    endif()
endforeach()

# --- The help script runs and prints every group -------------------------------------------------------
execute_process(COMMAND "${CMAKE_COMMAND}" -P "${ROOT}/cmake/idi/tools/help.cmake"
    RESULT_VARIABLE _rc OUTPUT_VARIABLE _out ERROR_VARIABLE _err)
if(NOT _rc EQUAL 0 OR NOT _err STREQUAL "")
    fail("cmake -P cmake/idi/tools/help.cmake failed (${_rc}):\n${_err}")
else()
    foreach(_g IN LISTS GROUPS)
        if(NOT _out MATCHES "\\[${_g}\\]\n")
            fail("help output has no group [${_g}]")
        endif()
    endforeach()
endif()

list(LENGTH SETTINGS _n)
if(NOT ERRORS STREQUAL "")
    message(FATAL_ERROR "Settings list check failed:\n${ERRORS}")
endif()
list(LENGTH TOKENS _t)
message(STATUS "Settings list check passed: ${_n} listed settings, ${_t} IDI names in the framework checked")
