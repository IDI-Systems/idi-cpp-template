#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Finds the repository's git pre-commit hook. Shared by the installer (MODE=install-hook in lint.cmake) and the
# configure-time check (idi_git_hooks.cmake), so both look in the same place.
#

# Text in the hook file the installer writes.
set(_IDICMAKE_HOOK_MARKER "idi-cmake pre-commit hook")

# _idicmake_find_pre_commit_hook(<source dir> <state var> <hook path var> <repository top var>)
#
# States:
#   NO_GIT      git was not found
#   NO_REPO     the folder is not in a git work tree (or git refuses to use it)
#   MISSING     no pre-commit hook
#   FOREIGN     a pre-commit hook that does not run the framework's
#   INSTALLED   the installed hook, or another hook that calls cmake/idi/tools/pre-commit
function(_idicmake_find_pre_commit_hook SOURCE_DIR OUT_STATE OUT_PATH OUT_TOP)
    set(${OUT_PATH} "" PARENT_SCOPE)
    set(${OUT_TOP} "" PARENT_SCOPE)

    find_program(_git git NO_CACHE)
    if(NOT _git)
        set(${OUT_STATE} NO_GIT PARENT_SCOPE)
        return()
    endif()

    execute_process(COMMAND "${_git}" rev-parse --show-toplevel
        WORKING_DIRECTORY "${SOURCE_DIR}" RESULT_VARIABLE _rc OUTPUT_VARIABLE _top OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
    if(NOT _rc EQUAL 0 OR _top STREQUAL "")
        set(${OUT_STATE} NO_REPO PARENT_SCOPE)
        return()
    endif()

    # Handles worktrees and core.hooksPath. Run from the top: git resolves a relative core.hooksPath from there.
    execute_process(COMMAND "${_git}" rev-parse --git-path hooks
        WORKING_DIRECTORY "${_top}" OUTPUT_VARIABLE _hooks OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
    file(TO_CMAKE_PATH "${_top}" _top)
    file(TO_CMAKE_PATH "${_hooks}" _hooks)
    if(NOT IS_ABSOLUTE "${_hooks}")
        set(_hooks "${_top}/${_hooks}")
    endif()
    set(_hook "${_hooks}/pre-commit")

    set(_state MISSING)
    if(EXISTS "${_hook}")
        set(_state FOREIGN)
        file(READ "${_hook}" _text)
        foreach(_needle "${_IDICMAKE_HOOK_MARKER}" "cmake/idi/tools/pre-commit")
            string(FIND "${_text}" "${_needle}" _pos)
            if(NOT _pos EQUAL -1)
                set(_state INSTALLED)
            endif()
        endforeach()
    endif()

    set(${OUT_STATE} ${_state} PARENT_SCOPE)
    set(${OUT_PATH} "${_hook}" PARENT_SCOPE)
    set(${OUT_TOP} "${_top}" PARENT_SCOPE)
endfunction()
