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

function(idi_get_repo_information REPO_DIR)
    find_package(Git)
    if(NOT Git_FOUND)
        message(FATAL_ERROR "Git could not be found!")
    endif()
    execute_process(COMMAND ${GIT_EXECUTABLE} "status" "--porcelain" WORKING_DIRECTORY ${REPO_DIR} OUTPUT_VARIABLE IDI_TEST_REPO_PORCELAIN)
    if("${IDI_TEST_REPO_PORCELAIN}" STREQUAL "")
        set(IDI_REPO_IS_PORCELAIN
            true
            PARENT_SCOPE
        )
    else()
        set(IDI_REPO_IS_PORCELAIN
            false
            PARENT_SCOPE
        )
    endif()
    execute_process(COMMAND ${GIT_EXECUTABLE} "tag" "--points-at" "HEAD" WORKING_DIRECTORY ${REPO_DIR} OUTPUT_VARIABLE IDI_GET_REPO_TAG)
    string(STRIP "${IDI_GET_REPO_TAG}" IDI_GET_REPO_TAG)
    set(IDI_REPO_TAG
            "${IDI_GET_REPO_TAG}"
            PARENT_SCOPE
        )
    execute_process(COMMAND ${GIT_EXECUTABLE} "rev-parse" "HEAD" WORKING_DIRECTORY ${REPO_DIR} OUTPUT_VARIABLE IDI_GET_REPO_SHA1)
    string(STRIP "${IDI_GET_REPO_SHA1}" IDI_GET_REPO_SHA1)
    set(IDI_REPO_SHA1
            "${IDI_GET_REPO_SHA1}"
            PARENT_SCOPE
        )
    execute_process(COMMAND ${GIT_EXECUTABLE} "rev-parse" "--abbrev-ref" "HEAD" WORKING_DIRECTORY ${REPO_DIR} OUTPUT_VARIABLE IDI_GET_REPO_BRANCH)
    string(STRIP "${IDI_GET_REPO_BRANCH}" IDI_GET_REPO_BRANCH)
    set(IDI_REPO_BRANCH
            "${IDI_GET_REPO_BRANCH}"
            PARENT_SCOPE
        )

    execute_process(COMMAND ${GIT_EXECUTABLE} "branch" "--show-current" WORKING_DIRECTORY ${REPO_DIR} OUTPUT_VARIABLE IDI_TEST_IS_TRACKING_BRANCH)
    if("${IDI_TEST_IS_TRACKING_BRANCH}" STREQUAL "")
        set(IDI_REPO_IS_TRACKING_BRANCH
                false
                PARENT_SCOPE
            )
    else()
        set(IDI_REPO_IS_TRACKING_BRANCH
            true
            PARENT_SCOPE
        )
    endif()
    set(IDI_REPO_BRANCH_IS_AHEAD
            false
            PARENT_SCOPE
        )
    if(IDI_REPO_IS_TRACKING_BRANCH)
        execute_process(COMMAND ${GIT_EXECUTABLE} "fetch" WORKING_DIRECTORY ${REPO_DIR} OUTPUT_VARIABLE JUNK)
        execute_process(COMMAND ${GIT_EXECUTABLE} "status" "-sb" WORKING_DIRECTORY ${REPO_DIR} OUTPUT_VARIABLE IDI_TEST_IS_UP_TO_DATE)
        string(REGEX MATCHALL "##.*\[behind [0-9]+\]$" IDI_TEST_BEHIND ${IDI_TEST_IS_UP_TO_DATE})
        if (IDI_TEST_BEHIND)
            set(IDI_REPO_BRANCH_IS_AHEAD
                    true
                    PARENT_SCOPE
                )
        else()
            set(IDI_REPO_BRANCH_IS_AHEAD
                false
                PARENT_SCOPE
            )
        endif()
    endif()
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

    set(IDI_DO_POPULATE false)

    __idi_local_dependency_path(${IDI_DEP_NAME} IDI_DEP_LOCAL_PATH)

    if(NOT IDI_DEP_LOCAL_PATH STREQUAL "")
        # Redirected to a local path: use it as it is. No git checks, fetch, update or sync.
        set(IDI_DEP_SOURCE_DIR "${IDI_DEP_LOCAL_PATH}")
        set(IDI_DEP_BINARY_DIR "${CMAKE_BINARY_DIR}/_deps/${IDI_DEP_NAME_LOWER}")
        message(STATUS "Dependency '${IDI_DEP_NAME}' uses the local path ${IDI_DEP_LOCAL_PATH}, not ${IDI_DEP_URL} at ref ${IDI_DEP_TAG}")
    elseif(IDI_DEP_THIRD_PARTY)
        set(IDI_DEP_SOURCE_DIR "${IDICMAKE_EXTERNAL_THIRD_PARTY_LIB_DIR}/${IDI_DEP_NAME}")
        set(IDI_DEP_BINARY_DIR "${CMAKE_BINARY_DIR}/_deps/${IDI_DEP_NAME_LOWER}")
        if(EXISTS ${IDI_DEP_SOURCE_DIR} AND EXISTS "${IDI_DEP_SOURCE_DIR}/.git")

            idi_get_repo_information(${IDI_DEP_SOURCE_DIR})

            message(DEBUG "${IDI_DEP_NAME} IDI_DEP_TAG: ${IDI_DEP_TAG}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_IS_PORCELAIN: ${IDI_REPO_IS_PORCELAIN}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_TAG: ${IDI_REPO_TAG}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_SHA1: ${IDI_REPO_SHA1}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_BRANCH: ${IDI_REPO_BRANCH}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_IS_TRACKING_BRANCH: ${IDI_REPO_IS_TRACKING_BRANCH}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_BRANCH_IS_AHEAD: ${IDI_REPO_BRANCH_IS_AHEAD}")

            if(NOT IDI_REPO_IS_PORCELAIN)
                message(WARNING "Third-party dependency '${IDI_DEP_NAME}' has uncomitted or untracked files.")
            endif()

            idi_commit_starts_with("${IDI_REPO_SHA1}" "${IDI_DEP_TAG}")

            if (
                (NOT ("${IDI_REPO_TAG}" STREQUAL "${IDI_DEP_TAG}")) AND
                (NOT IDI_REPO_SHA1_SAME) AND
                (NOT ("${IDI_REPO_BRANCH}" STREQUAL "${IDI_DEP_TAG}"))
                )
                set(IDI_DO_POPULATE true)
            endif()

            if(IDI_REPO_IS_PORCELAIN AND IDI_REPO_IS_TRACKING_BRANCH AND IDI_REPO_BRANCH_IS_AHEAD)
                message(STATUS "Updating ${IDI_DEP_NAME} to current head of branch '${IDI_DEP_TAG}'")
                set(IDI_DO_POPULATE true)
            endif()

        else()
            set(IDI_DO_POPULATE true)
        endif()
    else()
        set(IDI_DEP_SOURCE_DIR "${IDICMAKE_EXTERNAL_LIB_DIR}/${IDI_DEP_NAME}")
        set(IDI_DEP_BINARY_DIR "${CMAKE_BINARY_DIR}/_deps/${IDI_DEP_NAME_LOWER}")
        if(EXISTS ${IDI_DEP_SOURCE_DIR} AND EXISTS "${IDI_DEP_SOURCE_DIR}/.git")

            idi_get_repo_information(${IDI_DEP_SOURCE_DIR})

            message(DEBUG "${IDI_DEP_NAME} IDI_DEP_TAG: ${IDI_DEP_TAG}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_IS_PORCELAIN: ${IDI_REPO_IS_PORCELAIN}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_TAG: ${IDI_REPO_TAG}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_SHA1: ${IDI_REPO_SHA1}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_BRANCH: ${IDI_REPO_BRANCH}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_IS_TRACKING_BRANCH: ${IDI_REPO_IS_TRACKING_BRANCH}")
            message(DEBUG "${IDI_DEP_NAME} IDI_REPO_BRANCH_IS_AHEAD: ${IDI_REPO_BRANCH_IS_AHEAD}")

            if(NOT IDI_REPO_IS_PORCELAIN)
                message(WARNING "First-party dependency '${IDI_DEP_NAME}' has uncomitted or untracked files.")
            endif()

            idi_commit_starts_with("${IDI_REPO_SHA1}" "${IDI_DEP_TAG}")

            set(IDI_REPO_SAME_COMMIT true)

            if (
                (NOT ("${IDI_REPO_TAG}" STREQUAL "${IDI_DEP_TAG}")) AND
                (NOT IDI_REPO_SHA1_SAME) AND
                (NOT ("${IDI_REPO_BRANCH}" STREQUAL "${IDI_DEP_TAG}"))
                )
                message(WARNING "First-party dependency '${IDI_DEP_NAME}' is not on the same commit as defined by configuration. ${IDI_DEP_TAG} != ${IDI_REPO_TAG}|${IDI_REPO_SHA1}|${IDI_REPO_BRANCH}")
                set(IDI_REPO_SAME_COMMIT false)
            endif()

            if(IDI_REPO_IS_PORCELAIN AND IDI_REPO_IS_TRACKING_BRANCH AND IDI_REPO_BRANCH_IS_AHEAD)
                message(STATUS "Updating ${IDI_DEP_NAME} to current head of branch '${IDI_DEP_TAG}'")
                set(IDI_DO_POPULATE true)
            endif()


            if(IDI_SYNC_DEPENDENCIES)
                if(NOT IDI_REPO_IS_PORCELAIN)
                    message(FATAL_ERROR "Attempted to sync dependencies but first-party dependency '${IDI_DEP_NAME}' has uncomitted or untracked files, commit or stash changes and try again.")
                else()
                    set(IDI_DO_POPULATE true)
                endif()
            endif()

        else()
            set(IDI_DO_POPULATE true)
        endif()
    endif()

    set_property(GLOBAL PROPERTY "IDICMAKE_DEP_SOURCE_DIR_${IDI_DEP_NAME_LOWER}" "${IDI_DEP_SOURCE_DIR}")

    if(${IDI_DO_POPULATE})
        message(STATUS "Populating dependency '${IDI_DEP_NAME}' from ${IDI_DEP_URL} at ref ${IDI_DEP_TAG}")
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
