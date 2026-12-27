#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Warns at the end of configuration when this clone does not have the pre-commit hook (cmake/idi/tools/pre-commit,
# installed by the install-git-hooks target). Git does not install hooks on clone, so each developer has to.
#
# Turn it off with IDICMAKE_WARN_GIT_HOOKS=OFF. Silent for subprojects, on CI, outside a git repository, and when the
# project defines its own install-git-hooks target.
#

include_guard(GLOBAL)

include("${CMAKE_CURRENT_LIST_DIR}/../scripts/git-hooks.cmake")

idi_declare_setting(IDICMAKE_WARN_GIT_HOOKS)

# ---------------------------------------------------------------------------
# idi_git_hooks_setup() — schedules the check for the end of configuration.
# Called by the framework at the end of idi_init(), after everything else that defers work, so that the warning is the
# last message of the configure step. A no-op when this project is a subproject.
# ---------------------------------------------------------------------------
function(idi_git_hooks_setup)
    if(IDICMAKE_IS_SUBDIRECTORY)
        return()
    endif()
    cmake_language(DEFER DIRECTORY ${CMAKE_SOURCE_DIR} CALL _idicmake_check_git_hooks)
endfunction()

function(_idicmake_check_git_hooks)
    if(NOT IDICMAKE_WARN_GIT_HOOKS)
        return()
    endif()

    # GitLab and GitHub set CI; Jenkins sets JENKINS_URL.
    if(NOT "$ENV{CI}" MATCHES "^(|0|false)$" OR NOT "$ENV{JENKINS_URL}" STREQUAL "")
        return()
    endif()

    # A project with its own install-git-hooks target manages its hooks itself.
    get_property(_ours GLOBAL PROPERTY _IDICMAKE_HAS_HOOK_TARGET)
    if(NOT _ours)
        return()
    endif()

    _idicmake_find_pre_commit_hook("${CMAKE_SOURCE_DIR}" _state _hook _top)
    if(_state STREQUAL "MISSING")
        set(_problem "The git pre-commit hook is not installed in this clone.")
        set(_fix "Install it once per clone:\n"
            "  cmake --build \"${CMAKE_BINARY_DIR}\" --target install-git-hooks")
    elseif(_state STREQUAL "FOREIGN")
        set(_problem "This clone has a git pre-commit hook that does not run the project's format check.")
        set(_fix "Call cmake/idi/tools/pre-commit from your hook:\n  ${_hook}")
    else()
        return()
    endif()
    list(JOIN _fix "" _fix)

    message(WARNING "[Git hooks] ${_problem}\n"
        "CI runs the same format check, plus clang-tidy, and may fail if the local checks do not pass. "
        "The hook checks the format of staged C/C++ files before each commit.\n"
        "${_fix}\n"
        "Run all the CI lint checks: cmake/idi/tools/lint.sh (lint.bat on Windows)\n"
        "Hide this warning: -DIDICMAKE_WARN_GIT_HOOKS=OFF")
endfunction()
