#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#

# cpm_parse_option is provided from the CPM library under an MIT license
#
# CPM.cmake - CMake's missing package manager
# ===========================================
# See https://github.com/cpm-cmake/CPM.cmake for usage and update instructions.
#
# MIT License

# Lower-case names of the dependencies added in this configure run. A plain CMake consumer that adds two IDI projects
# side by side loads this file once per project, so only the first load of a run clears the list (global properties
# start empty in every run, the cache does not). Clearing it again made the second project add its own copy of a
# dependency the first one had already added.
get_property(__idi_dep_list_cleared GLOBAL PROPERTY IDICMAKE_DEP_NAME_LIST_CLEARED)
if(NOT __idi_dep_list_cleared)
    set(IDICMAKE_DEP_NAME_LIST "" CACHE INTERNAL "")
    set_property(GLOBAL PROPERTY IDICMAKE_DEP_NAME_LIST_CLEARED true)
endif()
unset(__idi_dep_list_cleared)

# splits a package option
function(cpm_parse_option OPTION)
  string(REGEX MATCH "^[^ ]+" OPTION_KEY "${OPTION}")
  string(LENGTH "${OPTION}" OPTION_LENGTH)
  string(LENGTH "${OPTION_KEY}" OPTION_KEY_LENGTH)
  if(OPTION_KEY_LENGTH STREQUAL OPTION_LENGTH)
    # no value for key provided, assume user wants to set option to "ON"
    set(OPTION_VALUE "ON")
  else()
    math(EXPR OPTION_KEY_LENGTH "${OPTION_KEY_LENGTH}+1")
    string(SUBSTRING "${OPTION}" "${OPTION_KEY_LENGTH}" "-1" OPTION_VALUE)
  endif()
  set(OPTION_KEY
      "${OPTION_KEY}"
      PARENT_SCOPE
  )
  set(OPTION_VALUE
      "${OPTION_VALUE}"
      PARENT_SCOPE
  )
endfunction()

# Inspects the clone in REPO_DIR. Sets IDI_REPO_IS_VALID (false when git cannot read it; IDI_REPO_ERROR then says why
# and the other values are empty), IDI_REPO_IS_PORCELAIN, IDI_REPO_TAG, IDI_REPO_SHA1, IDI_REPO_BRANCH,
# IDI_REPO_IS_TRACKING_BRANCH and IDI_REPO_BRANCH_IS_AHEAD (true when the branch is *behind* its upstream).
# Every git command names REPO_DIR/.git as the repository: git's own search would go on to a parent repository when the
# clone is broken, and a clone in lib/ is inside the project's own repository.
function(idi_get_repo_information REPO_DIR)
    find_package(Git)
    if(NOT Git_FOUND)
        message(FATAL_ERROR "Git could not be found!")
    endif()
    set(__git "${GIT_EXECUTABLE}" --git-dir=.git)

    set(IDI_REPO_IS_VALID false)
    set(IDI_REPO_ERROR "")
    set(IDI_REPO_IS_PORCELAIN false)
    set(IDI_REPO_TAG "")
    set(IDI_REPO_SHA1 "")
    set(IDI_REPO_BRANCH "")
    set(IDI_REPO_IS_TRACKING_BRANCH false)
    set(IDI_REPO_BRANCH_IS_AHEAD false)

    execute_process(COMMAND ${__git} rev-parse --verify HEAD WORKING_DIRECTORY "${REPO_DIR}"
        RESULT_VARIABLE __result OUTPUT_VARIABLE __sha1 ERROR_VARIABLE __error
        OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_STRIP_TRAILING_WHITESPACE)
    if(__result EQUAL 0)
        execute_process(COMMAND ${__git} status --porcelain WORKING_DIRECTORY "${REPO_DIR}"
            RESULT_VARIABLE __result OUTPUT_VARIABLE __porcelain ERROR_VARIABLE __error
            ERROR_STRIP_TRAILING_WHITESPACE)
    endif()
    if(NOT __result EQUAL 0)
        if(__error STREQUAL "")
            set(__error "git exited with ${__result}")
        endif()
        set(IDI_REPO_ERROR "${__error}")
        return(PROPAGATE IDI_REPO_IS_VALID IDI_REPO_ERROR IDI_REPO_IS_PORCELAIN IDI_REPO_TAG IDI_REPO_SHA1
            IDI_REPO_BRANCH IDI_REPO_IS_TRACKING_BRANCH IDI_REPO_BRANCH_IS_AHEAD)
    endif()

    set(IDI_REPO_IS_VALID true)
    set(IDI_REPO_SHA1 "${__sha1}")
    if(__porcelain STREQUAL "")
        set(IDI_REPO_IS_PORCELAIN true)
    endif()

    execute_process(COMMAND ${__git} tag --points-at HEAD WORKING_DIRECTORY "${REPO_DIR}"
        OUTPUT_VARIABLE IDI_REPO_TAG OUTPUT_STRIP_TRAILING_WHITESPACE)
    execute_process(COMMAND ${__git} rev-parse --abbrev-ref HEAD WORKING_DIRECTORY "${REPO_DIR}"
        OUTPUT_VARIABLE IDI_REPO_BRANCH OUTPUT_STRIP_TRAILING_WHITESPACE)
    execute_process(COMMAND ${__git} branch --show-current WORKING_DIRECTORY "${REPO_DIR}"
        OUTPUT_VARIABLE __current OUTPUT_STRIP_TRAILING_WHITESPACE)

    if(NOT __current STREQUAL "")
        set(IDI_REPO_IS_TRACKING_BRANCH true)
        execute_process(COMMAND ${__git} fetch WORKING_DIRECTORY "${REPO_DIR}" OUTPUT_QUIET)
        execute_process(COMMAND ${__git} status -sb WORKING_DIRECTORY "${REPO_DIR}" OUTPUT_VARIABLE __status)
        string(REGEX MATCH "^##[^\n]*\\[behind [0-9]+\\]" __behind "${__status}")
        if(__behind)
            set(IDI_REPO_BRANCH_IS_AHEAD true)
        endif()
    endif()

    return(PROPAGATE IDI_REPO_IS_VALID IDI_REPO_ERROR IDI_REPO_IS_PORCELAIN IDI_REPO_TAG IDI_REPO_SHA1
        IDI_REPO_BRANCH IDI_REPO_IS_TRACKING_BRANCH IDI_REPO_BRANCH_IS_AHEAD)
endfunction()

function(idi_commit_starts_with ACTUAL_SHA1 CHECK_SHA1)
    set(IDI_REPO_SHA1_SAME false)
    string(FIND "${ACTUAL_SHA1}" "${CHECK_SHA1}" IDI_STARTS_WITH_SHA1)
    if("${IDI_STARTS_WITH_SHA1}" EQUAL 0)
        set(IDI_REPO_SHA1_SAME true)
    endif()
    return(PROPAGATE IDI_REPO_SHA1_SAME)
endfunction()

# Resolves the local path a dependency is redirected to with CMake's own FETCHCONTENT_SOURCE_DIR_<UPPERNAME>
# variable into OUT_VAR, empty if it is not redirected. FetchContent itself leaves an empty cache entry of that name
# behind for every dependency it populates, so empty means unset.
function(__idi_local_dependency_path IDI_DEP_NAME OUT_VAR)
    string(TOUPPER "${IDI_DEP_NAME}" __name_upper)
    set(__var "FETCHCONTENT_SOURCE_DIR_${__name_upper}")
    set(__path "${${__var}}")
    if(NOT __path STREQUAL "")
        if(NOT IS_ABSOLUTE "${__path}")
            message(FATAL_ERROR "${__var} must be an absolute path, got '${__path}'.")
        endif()
        if(NOT IS_DIRECTORY "${__path}")
            message(FATAL_ERROR "${__var} is set to '${__path}', which is not a directory.")
        endif()
        cmake_path(NORMAL_PATH __path)
    endif()
    set(${OUT_VAR} "${__path}" PARENT_SCOPE)
endfunction()

# Forgets that this build folder ever populated the dependency. FetchContent records the clone in the build folder
# while the clone itself is in lib/, so after lib/ was deleted or damaged it would skip the clone and fail in its
# update step ("not a git repository"). Covers both the sub-build (CMP0168 OLD) and the direct (NEW) layout.
function(__idi_clear_fetch_state IDI_DEP_NAME_LOWER)
    set(__base "${FETCHCONTENT_BASE_DIR}")
    if(__base STREQUAL "")
        set(__base "${CMAKE_BINARY_DIR}/_deps")
    endif()
    file(REMOVE_RECURSE
        "${__base}/${IDI_DEP_NAME_LOWER}-subbuild"
        "${__base}/${IDI_DEP_NAME_LOWER}-stamp"
        "${CMAKE_BINARY_DIR}/CMakeFiles/fc-stamp/${IDI_DEP_NAME_LOWER}")
endfunction()

function(__idi_sync_git IDI_DEP_NAME IDI_DEP_DIR)
    execute_process(COMMAND "${GIT_EXECUTABLE}" --git-dir=.git ${ARGN} WORKING_DIRECTORY "${IDI_DEP_DIR}"
        RESULT_VARIABLE __result OUTPUT_VARIABLE __output ERROR_VARIABLE __output)
    if(NOT __result EQUAL 0)
        string(JOIN " " __command ${ARGN})
        message(FATAL_ERROR "Syncing dependency '${IDI_DEP_NAME}' in ${IDI_DEP_DIR}: 'git ${__command}' failed:\n${__output}")
    endif()
endfunction()

# Brings an existing, working clone to IDI_DEP_TAG with git itself: fetch from IDI_DEP_URL, then check out the tag or
# commit (detached), or the branch, fast-forwarding a local branch of that name. The folder is never deleted, so other
# branches and stashes stay; it stops instead of dropping commits that are on no branch or would need a merge.
function(__idi_sync_clone IDI_DEP_NAME IDI_DEP_DIR IDI_DEP_URL IDI_DEP_TAG)
    set(__git "${GIT_EXECUTABLE}" --git-dir=.git)

    execute_process(COMMAND ${__git} remote get-url origin WORKING_DIRECTORY "${IDI_DEP_DIR}"
        RESULT_VARIABLE __result OUTPUT_VARIABLE __origin OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
    if(NOT __result EQUAL 0)
        __idi_sync_git(${IDI_DEP_NAME} "${IDI_DEP_DIR}" remote add origin "${IDI_DEP_URL}")
    elseif(NOT __origin STREQUAL IDI_DEP_URL)
        message(STATUS "Dependency '${IDI_DEP_NAME}': origin changes from ${__origin} to ${IDI_DEP_URL}")
        __idi_sync_git(${IDI_DEP_NAME} "${IDI_DEP_DIR}" remote set-url origin "${IDI_DEP_URL}")
    endif()
    __idi_sync_git(${IDI_DEP_NAME} "${IDI_DEP_DIR}" fetch --tags --force origin)

    # Commits on a detached HEAD that no branch or tag holds would only be left in the reflog.
    execute_process(COMMAND ${__git} branch --show-current WORKING_DIRECTORY "${IDI_DEP_DIR}"
        OUTPUT_VARIABLE __current OUTPUT_STRIP_TRAILING_WHITESPACE)
    if(__current STREQUAL "")
        execute_process(COMMAND ${__git} for-each-ref --count=1 --contains HEAD WORKING_DIRECTORY "${IDI_DEP_DIR}"
            OUTPUT_VARIABLE __holders OUTPUT_STRIP_TRAILING_WHITESPACE)
        if(__holders STREQUAL "")
            message(FATAL_ERROR "Dependency '${IDI_DEP_NAME}' in ${IDI_DEP_DIR} has commits on a detached HEAD that no "
                "branch or tag holds. Create a branch for them (git switch -c <name>), then configure again.")
        endif()
    endif()

    execute_process(COMMAND ${__git} rev-parse --verify -q "refs/remotes/origin/${IDI_DEP_TAG}" WORKING_DIRECTORY "${IDI_DEP_DIR}"
        RESULT_VARIABLE __not_branch OUTPUT_QUIET ERROR_QUIET)
    if(__not_branch EQUAL 0)
        # git creates the local branch from origin/<branch> when there is none
        __idi_sync_git(${IDI_DEP_NAME} "${IDI_DEP_DIR}" checkout -q "${IDI_DEP_TAG}" --)
        execute_process(COMMAND ${__git} merge --ff-only -q "origin/${IDI_DEP_TAG}" WORKING_DIRECTORY "${IDI_DEP_DIR}"
            RESULT_VARIABLE __result OUTPUT_VARIABLE __output ERROR_VARIABLE __output)
        if(NOT __result EQUAL 0)
            message(FATAL_ERROR "Dependency '${IDI_DEP_NAME}' in ${IDI_DEP_DIR}: local branch '${IDI_DEP_TAG}' has commits that "
                "are not on origin/${IDI_DEP_TAG}, so it cannot be fast-forwarded. Push or move them, then configure again.\n${__output}")
        endif()
    else()
        __idi_sync_git(${IDI_DEP_NAME} "${IDI_DEP_DIR}" checkout -q --detach "${IDI_DEP_TAG}" --)
    endif()

    if(EXISTS "${IDI_DEP_DIR}/.gitmodules")
        __idi_sync_git(${IDI_DEP_NAME} "${IDI_DEP_DIR}" submodule update --init --recursive)
    endif()
    message(STATUS "Synced dependency '${IDI_DEP_NAME}' to ${IDI_DEP_TAG}")
endfunction()

# Source directory of a dependency added earlier with idi_add_first_party_dependency() or
# idi_add_third_party_dependency(), wherever it came from (lib/, or a local path).
function(idi_get_dependency_source_dir IDI_DEP_NAME OUT_VAR)
    string(TOLOWER "${IDI_DEP_NAME}" __name_lower)
    get_property(__dir GLOBAL PROPERTY "IDICMAKE_DEP_SOURCE_DIR_${__name_lower}")
    if(NOT __dir)
        message(FATAL_ERROR "idi_get_dependency_source_dir: no dependency named '${IDI_DEP_NAME}' has been added.")
    endif()
    set(${OUT_VAR} "${__dir}" PARENT_SCOPE)
endfunction()

function(__idi_add_dependency IDI_DEP_NAME IDI_DEP_URL IDI_DEP_TAG IDI_DEP_THIRD_PARTY IDI_DEP_CALLED_FROM)
    set(options DOWNLOAD_ONLY)
    set(multiValueArgs DEP_OPTIONS)
    cmake_parse_arguments(IDI "${options}" "${oneValueArgs}"
    "${multiValueArgs}" ${ARGN} )

    string(TOLOWER ${IDI_DEP_NAME} IDI_DEP_NAME_LOWER)

    set(__IDICMAKE_DEP_NAME_LIST "${IDICMAKE_DEP_NAME_LIST}")

    list(FIND __IDICMAKE_DEP_NAME_LIST ${IDI_DEP_NAME_LOWER} IDI_DEP_FOUND)
    # Also set by an older framework copy of a sibling project, which clears the list when it loads.
    get_property(IDI_DEP_ADDED_FROM GLOBAL PROPERTY "IDICMAKE_DEP_SOURCE_DIR_${IDI_DEP_NAME_LOWER}")

    message(TRACE "Dependency list before check: ${IDI_DEP_CALLED_FROM}:${IDI_DEP_NAME_LOWER}: ${__IDICMAKE_DEP_NAME_LIST}")

    # The first project to add a name wins for the whole build; later ones use its targets.
    if(NOT IDI_DEP_FOUND EQUAL -1 OR IDI_DEP_ADDED_FROM)
        if(IDI_DEP_ADDED_FROM)
            message(STATUS "${IDI_DEP_NAME} already added (from ${IDI_DEP_ADDED_FROM}), skipping.")
        else()
            message(STATUS "${IDI_DEP_NAME} already added, skipping.")
        endif()
        return()
    endif()

    list(APPEND __IDICMAKE_DEP_NAME_LIST  ${IDI_DEP_NAME_LOWER})
    set(IDICMAKE_DEP_NAME_LIST "${__IDICMAKE_DEP_NAME_LIST}" CACHE INTERNAL "" FORCE)

    message(TRACE "Dependency list after check: ${IDI_DEP_CALLED_FROM}:${IDI_DEP_NAME_LOWER}: ${IDICMAKE_DEP_NAME_LIST}")

    # IDI_DO_CLONE: there is no usable clone, FetchContent clones into an empty folder.
    # IDI_DO_SYNC: the existing clone is brought to IDI_DEP_TAG with git (__idi_sync_clone), never deleted.
    set(IDI_DO_CLONE false)
    set(IDI_DO_SYNC false)
    set(IDI_DEP_BINARY_DIR "${CMAKE_BINARY_DIR}/_deps/${IDI_DEP_NAME_LOWER}")

    __idi_local_dependency_path(${IDI_DEP_NAME} IDI_DEP_LOCAL_PATH)

    if(NOT IDI_DEP_LOCAL_PATH STREQUAL "")
        # Redirected to a local path: use it as it is. No git checks, fetch, update or sync.
        set(IDI_DEP_SOURCE_DIR "${IDI_DEP_LOCAL_PATH}")
        message(STATUS "Dependency '${IDI_DEP_NAME}' uses the local path ${IDI_DEP_LOCAL_PATH}, not ${IDI_DEP_URL} at ref ${IDI_DEP_TAG}")
    else()
        if(IDI_DEP_THIRD_PARTY)
            set(IDI_DEP_KIND "Third-party")
            set(IDI_DEP_SOURCE_DIR "${IDICMAKE_EXTERNAL_THIRD_PARTY_LIB_DIR}/${IDI_DEP_NAME}")
        else()
            set(IDI_DEP_KIND "First-party")
            set(IDI_DEP_SOURCE_DIR "${IDICMAKE_EXTERNAL_LIB_DIR}/${IDI_DEP_NAME}")
        endif()

        if(EXISTS "${IDI_DEP_SOURCE_DIR}/.git")
            idi_get_repo_information(${IDI_DEP_SOURCE_DIR})

            message(DEBUG "${IDI_DEP_NAME} IDI_DEP_TAG: ${IDI_DEP_TAG}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_IS_VALID: ${IDI_REPO_IS_VALID}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_IS_PORCELAIN: ${IDI_REPO_IS_PORCELAIN}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_TAG: ${IDI_REPO_TAG}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_SHA1: ${IDI_REPO_SHA1}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_BRANCH: ${IDI_REPO_BRANCH}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_IS_TRACKING_BRANCH: ${IDI_REPO_IS_TRACKING_BRANCH}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_BRANCH_IS_AHEAD: ${IDI_REPO_BRANCH_IS_AHEAD}")

            if(NOT IDI_REPO_IS_VALID)
                # e.g. a .git folder left half deleted
                if(IDI_DEP_THIRD_PARTY OR IDI_SYNC_DEPENDENCIES)
                    message(WARNING "${IDI_DEP_KIND} dependency '${IDI_DEP_NAME}' in ${IDI_DEP_SOURCE_DIR} is not a working git "
                        "repository, deleting it and cloning again. git: ${IDI_REPO_ERROR}")
                    set(IDI_DO_CLONE true)
                else()
                    message(WARNING "First-party dependency '${IDI_DEP_NAME}' in ${IDI_DEP_SOURCE_DIR} is not a working git "
                        "repository, so it is used as it is. git: ${IDI_REPO_ERROR}\nTo delete it and clone it again, "
                        "configure once with -DIDI_SYNC_DEPENDENCIES=ON, then set it OFF again (it stays in the cache).")
                endif()
            else()
                if(NOT IDI_REPO_IS_PORCELAIN)
                    message(WARNING "${IDI_DEP_KIND} dependency '${IDI_DEP_NAME}' has uncomitted or untracked files.")
                endif()

                idi_commit_starts_with("${IDI_REPO_SHA1}" "${IDI_DEP_TAG}")

                if (
                    (NOT ("${IDI_REPO_TAG}" STREQUAL "${IDI_DEP_TAG}")) AND
                    (NOT IDI_REPO_SHA1_SAME) AND
                    (NOT ("${IDI_REPO_BRANCH}" STREQUAL "${IDI_DEP_TAG}"))
                    )
                    if(IDI_DEP_THIRD_PARTY)
                        set(IDI_DO_SYNC true)
                    else()
                        message(WARNING "First-party dependency '${IDI_DEP_NAME}' is not on the same commit as defined by configuration. ${IDI_DEP_TAG} != ${IDI_REPO_TAG}|${IDI_REPO_SHA1}|${IDI_REPO_BRANCH}\n"
                            "To check out '${IDI_DEP_TAG}', configure once with -DIDI_SYNC_DEPENDENCIES=ON, then set it OFF again "
                            "(it stays in the cache). Sync needs a clean working tree and keeps your branches and stashes.")
                    endif()
                endif()

                # Only the branch the configuration names follows its upstream by itself.
                if(IDI_REPO_IS_PORCELAIN AND IDI_REPO_IS_TRACKING_BRANCH AND IDI_REPO_BRANCH_IS_AHEAD AND
                   "${IDI_REPO_BRANCH}" STREQUAL "${IDI_DEP_TAG}")
                    message(STATUS "Updating ${IDI_DEP_NAME} to current head of branch '${IDI_DEP_TAG}'")
                    set(IDI_DO_SYNC true)
                endif()

                if(IDI_SYNC_DEPENDENCIES AND NOT IDI_DEP_THIRD_PARTY)
                    set(IDI_DO_SYNC true)
                endif()

                if(IDI_DO_SYNC AND NOT IDI_REPO_IS_PORCELAIN)
                    message(FATAL_ERROR "${IDI_DEP_KIND} dependency '${IDI_DEP_NAME}' in ${IDI_DEP_SOURCE_DIR} has to be synced to "
                        "'${IDI_DEP_TAG}' but has uncomitted or untracked files, commit or stash changes and try again.")
                endif()
            endif()
        else()
            set(IDI_DO_CLONE true)
        endif()
    endif()

    set_property(GLOBAL PROPERTY "IDICMAKE_DEP_SOURCE_DIR_${IDI_DEP_NAME_LOWER}" "${IDI_DEP_SOURCE_DIR}")

    if(IDI_DO_CLONE)
        message(STATUS "Populating dependency '${IDI_DEP_NAME}' from ${IDI_DEP_URL} at ref ${IDI_DEP_TAG}")
        __idi_clear_fetch_state(${IDI_DEP_NAME_LOWER})
        FetchContent_Declare(
            ${IDI_DEP_NAME}
            GIT_REPOSITORY ${IDI_DEP_URL}
            GIT_TAG        ${IDI_DEP_TAG}
            SOURCE_DIR ${IDI_DEP_SOURCE_DIR}
            EXCLUDE_FROM_ALL
            SYSTEM
            # prevent FetchContent_MakeAvailable from adding it, we want to control when to add it
            SOURCE_SUBDIR pathThatDoesNotExist
        )

        if(${${IDI_DEP_NAME_LOWER}_POPULATED})
            message(DEBUG "${IDI_DEP_NAME} already populated, skipping.")
            return()
        endif()

        FetchContent_MakeAvailable(${IDI_DEP_NAME})
    elseif(IDI_DO_SYNC)
        __idi_sync_clone(${IDI_DEP_NAME} "${IDI_DEP_SOURCE_DIR}" "${IDI_DEP_URL}" "${IDI_DEP_TAG}")
    else()
        message(DEBUG "${IDI_DEP_NAME} already exists, skipping download.")
    endif()

    foreach(OPTION ${IDI_DEP_OPTIONS})
        cpm_parse_option("${OPTION}")
        set(${OPTION_KEY} "${OPTION_VALUE}")
    endforeach()

    if(NOT IDI_DOWNLOAD_ONLY)
        if (IDI_DEP_THIRD_PARTY)
            add_subdirectory(${IDI_DEP_SOURCE_DIR} ${IDI_DEP_BINARY_DIR} EXCLUDE_FROM_ALL SYSTEM)
        else()
            add_subdirectory(${IDI_DEP_SOURCE_DIR} ${IDI_DEP_BINARY_DIR})
        endif()
    endif()
    message(STATUS "Added dependency ${IDI_DEP_NAME}")
endfunction()

macro(idi_add_third_party_dependency IDI_DEP_NAME IDI_DEP_URL IDI_DEP_TAG)
    __idi_add_dependency(${IDI_DEP_NAME} ${IDI_DEP_URL} ${IDI_DEP_TAG} true ${CMAKE_CURRENT_LIST_DIR} ${ARGN})
endmacro()

macro(idi_add_first_party_dependency IDI_DEP_NAME IDI_DEP_URL IDI_DEP_TAG)
    __idi_add_dependency(${IDI_DEP_NAME} ${IDI_DEP_URL} ${IDI_DEP_TAG} false ${CMAKE_CURRENT_LIST_DIR} ${ARGN})
endmacro()
