#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Tests idi_add_dependency.cmake: FETCHCONTENT_SOURCE_DIR_<NAME>, idi_get_dependency_source_dir(), and how existing
# clones in lib/ are checked, synced (IDI_SYNC_DEPENDENCIES) and cloned again.
# Run with: cmake -P cmake/idi/tests/local_dependencies.cmake
# Uses local git repositories in a temporary folder; no network and no compiler.

cmake_minimum_required(VERSION 3.26)
find_package(Git REQUIRED)

set(FUNCTIONS "${CMAKE_CURRENT_LIST_DIR}/../functions/idi_add_dependency.cmake")
cmake_path(NORMAL_PATH FUNCTIONS)
string(RANDOM LENGTH 8 SUFFIX)
if(DEFINED ENV{TMPDIR})
    set(WORK "$ENV{TMPDIR}/idi-local-deps-${SUFFIX}")
elseif(DEFINED ENV{TEMP})
    file(TO_CMAKE_PATH "$ENV{TEMP}/idi-local-deps-${SUFFIX}" WORK)
else()
    set(WORK "/tmp/idi-local-deps-${SUFFIX}")
endif()
file(MAKE_DIRECTORY "${WORK}")

function(run_git dir)
    execute_process(COMMAND "${GIT_EXECUTABLE}" -c user.name=test -c user.email=test@example.invalid ${ARGN}
        WORKING_DIRECTORY "${dir}" OUTPUT_QUIET ERROR_QUIET COMMAND_ERROR_IS_FATAL ANY)
endfunction()

function(git_out dir out_var)
    execute_process(COMMAND "${GIT_EXECUTABLE}" ${ARGN} WORKING_DIRECTORY "${dir}"
        OUTPUT_VARIABLE out ERROR_QUIET OUTPUT_STRIP_TRAILING_WHITESPACE)
    set(${out_var} "${out}" PARENT_SCOPE)
endfunction()

# check(<name> <actual> <regex>): a state check after a configure
function(check name actual regex)
    if(NOT "${actual}" MATCHES "${regex}")
        message(SEND_ERROR "FAIL ${name}: '${actual}' does not match '${regex}'")
    endif()
endfunction()

# Projects live inside a repository of their own, as real ones do: git must never fall back to it when a clone in
# lib/ is broken.
run_git("${WORK}" init -q -b master)
run_git("${WORK}" commit -q --allow-empty -m outer-project)

# A dependency whose CMakeLists.txt reports where it was added from.
function(write_dependency dir marker)
    file(MAKE_DIRECTORY "${dir}")
    file(WRITE "${dir}/CMakeLists.txt" "message(STATUS \"ADDED ${marker}\")\n${ARGN}\n")
endfunction()

function(make_repo dir marker)
    write_dependency("${dir}" "${marker}" ${ARGN})
    run_git("${dir}" init -q -b master)
    run_git("${dir}" add -A)
    run_git("${dir}" commit -q -m init)
endfunction()

make_repo("${WORK}/remote/dep" remote-dep)
run_git("${WORK}/remote/dep" tag v1)
file(APPEND "${WORK}/remote/dep/CMakeLists.txt" "# v2\n")
run_git("${WORK}/remote/dep" commit -q -am v2)
run_git("${WORK}/remote/dep" tag v2)
make_repo("${WORK}/remote/outer" remote-outer
    "idi_add_first_party_dependency(dep \"${WORK}/remote/dep\" master)")
write_dependency("${WORK}/local dep" local-dep) # on purpose: a space in the path, and not a git repository
write_dependency("${WORK}/opt-dep" "opt \${OPT_A}")

# expect(<name> <pass|fail> MATCH <regex>... NOT_MATCH <regex>... ARGS <cmake args>... BODY <code>)
# KEEP reuses the project of an earlier test, so its lib/ folder is still there; with KEEP_BUILD its build folder too.
function(expect name outcome)
    cmake_parse_arguments(T "KEEP_BUILD" "BODY;KEEP" "MATCH;NOT_MATCH;ARGS" ${ARGN})
    set(dir "${WORK}/${name}")
    if(T_KEEP)
        set(dir "${WORK}/${T_KEEP}")
        if(NOT T_KEEP_BUILD)
            file(REMOVE_RECURSE "${dir}/build")
        endif()
    endif()
    file(WRITE "${dir}/CMakeLists.txt" "cmake_minimum_required(VERSION 3.26)
project(consumer LANGUAGES NONE)
include(FetchContent)
set(IDICMAKE_EXTERNAL_LIB_DIR \"\${CMAKE_SOURCE_DIR}/lib/first-party\")
set(IDICMAKE_EXTERNAL_THIRD_PARTY_LIB_DIR \"\${CMAKE_SOURCE_DIR}/lib/third-party\")
include(\"${FUNCTIONS}\")
${T_BODY}
")
    execute_process(COMMAND "${CMAKE_COMMAND}" -S "${dir}" -B "${dir}/build" ${T_ARGS}
        RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE output)
    # cmake wraps long error messages
    string(REGEX REPLACE "[ \n\r]+" " " flat "${output}")
    set(problems "")
    if(outcome STREQUAL "pass" AND NOT result EQUAL 0)
        list(APPEND problems "configure failed")
    elseif(outcome STREQUAL "fail" AND result EQUAL 0)
        list(APPEND problems "configure should have failed")
    endif()
    foreach(re IN LISTS T_MATCH)
        if(NOT flat MATCHES "${re}")
            list(APPEND problems "missing '${re}'")
        endif()
    endforeach()
    foreach(re IN LISTS T_NOT_MATCH)
        if(flat MATCHES "${re}")
            list(APPEND problems "unexpected '${re}'")
        endif()
    endforeach()
    if(problems)
        message("${output}")
        message(SEND_ERROR "FAIL ${name}: ${problems}")
    else()
        message(STATUS "ok   ${name}")
    endif()
endfunction()

set(ADD "idi_add_first_party_dependency(dep \"${WORK}/remote/dep\" master)")
set(ADD3 "idi_add_third_party_dependency(Dep \"${WORK}/remote/dep\" master)")
set(WHERE "idi_get_dependency_source_dir(DEP where)\nmessage(STATUS \"WHERE <\${where}>\")")
set(LOCAL "-DFETCHCONTENT_SOURCE_DIR_DEP=${WORK}/local dep")

expect(not-redirected pass BODY "${ADD}\n${WHERE}" MATCH "ADDED remote-dep" "WHERE .*/not-redirected/lib/first-party/dep>")
expect(redirected pass BODY "${ADD}\n${WHERE}" ARGS "${LOCAL}"
    MATCH "ADDED local-dep" "uses the local path" "WHERE .*/local dep>" NOT_MATCH "ADDED remote-dep" "Populating" "Warning")
if(EXISTS "${WORK}/redirected/lib")
    message(SEND_ERROR "FAIL redirected: lib/ was created")
endif()
expect(third-party pass BODY "${ADD3}\n${WHERE}" ARGS "${LOCAL}" MATCH "ADDED local-dep" "WHERE .*/local dep>" NOT_MATCH "Populating")
# The local path beats the clone "not-redirected" left in lib/, and the clone is used again without it.
expect(existing-clone pass KEEP not-redirected BODY "${ADD}" ARGS "${LOCAL}" MATCH "ADDED local-dep" NOT_MATCH "ADDED remote-dep")
expect(clone-again pass KEEP not-redirected BODY "${ADD}" MATCH "ADDED remote-dep")
expect(sync pass BODY "${ADD}" ARGS "${LOCAL}" -DIDI_SYNC_DEPENDENCIES=ON MATCH "ADDED local-dep" NOT_MATCH "Populating")
expect(download-only pass BODY "idi_add_first_party_dependency(dep \"${WORK}/remote/dep\" master DOWNLOAD_ONLY)\n${WHERE}" ARGS "${LOCAL}"
    MATCH "WHERE .*/local dep>" NOT_MATCH "ADDED" "Populating")
expect(options pass BODY "idi_add_first_party_dependency(opt \"${WORK}/remote/dep\" master DEP_OPTIONS \"OPT_A value\")"
    ARGS "-DFETCHCONTENT_SOURCE_DIR_OPT=${WORK}/opt-dep" MATCH "ADDED opt value")
expect(transitive pass BODY "idi_add_first_party_dependency(outer \"${WORK}/remote/outer\" master)" ARGS "${LOCAL}"
    MATCH "ADDED remote-outer" "ADDED local-dep" NOT_MATCH "ADDED remote-dep")

# Two projects side by side, each with its own lib/ and loading its own copy of the functions, as under a plain CMake
# consumer of two IDI projects: the first adds the dependency, the second uses it instead of adding its own copy.
foreach(sibling a b)
    file(WRITE "${WORK}/siblings/${sibling}/CMakeLists.txt"
        "set(IDICMAKE_EXTERNAL_LIB_DIR \"\${CMAKE_CURRENT_SOURCE_DIR}/lib/first-party\")
set(IDICMAKE_EXTERNAL_THIRD_PARTY_LIB_DIR \"\${CMAKE_CURRENT_SOURCE_DIR}/lib/third-party\")
include(\"${FUNCTIONS}\")
${ADD3}
idi_get_dependency_source_dir(Dep where)
message(STATUS \"WHERE-${sibling} <\${where}>\")
")
endforeach()
expect(siblings pass BODY "add_subdirectory(a)\nadd_subdirectory(b)"
    MATCH "ADDED remote-dep" "Dep already added" "WHERE-b <.*/siblings/a/lib/third-party/Dep>"
    NOT_MATCH "ADDED remote-dep.*ADDED remote-dep" "/siblings/b/lib")
# Again in the same build folder: the cached name list must not make both skip it.
execute_process(COMMAND "${CMAKE_COMMAND}" "${WORK}/siblings/build"
    RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE output)
string(REGEX MATCHALL "ADDED remote-dep" added "${output}")
list(LENGTH added added)
if(NOT result EQUAL 0 OR NOT added EQUAL 1)
    message("${output}")
    message(SEND_ERROR "FAIL siblings-again: result ${result}, added ${added} times (expected once)")
else()
    message(STATUS "ok   siblings-again")
endif()
expect(missing-path fail BODY "${ADD}" ARGS "-DFETCHCONTENT_SOURCE_DIR_DEP=${WORK}/nowhere" MATCH "which is not a directory")
expect(relative-path fail BODY "${ADD}" ARGS "-DFETCHCONTENT_SOURCE_DIR_DEP:STRING=some/where" MATCH "must be an absolute path")
expect(empty-path pass BODY "${ADD}" ARGS "-DFETCHCONTENT_SOURCE_DIR_DEP=" MATCH "ADDED remote-dep")
expect(unknown-name fail BODY "${WHERE}" MATCH "no dependency named 'DEP'")

# Existing clones in lib/
set(V1 "idi_add_first_party_dependency(dep \"${WORK}/remote/dep\" v1)")
set(V2 "idi_add_first_party_dependency(dep \"${WORK}/remote/dep\" v2)")
set(V3RD1 "idi_add_third_party_dependency(Dep \"${WORK}/remote/dep\" v1)")
set(V3RD2 "idi_add_third_party_dependency(Dep \"${WORK}/remote/dep\" v2)")
set(SYNC -DIDI_SYNC_DEPENDENCIES=ON)
set(CLONE "lib/first-party/dep")

# The build folder remembers a clone that is gone: it must clone again, not fail in FetchContent's update step.
expect(stale pass BODY "${V1}" MATCH "ADDED remote-dep")
file(REMOVE_RECURSE "${WORK}/stale/lib")
expect(stale-lib-deleted pass KEEP stale KEEP_BUILD BODY "${V1}" MATCH "Populating" "ADDED remote-dep" NOT_MATCH "not a git repository")
expect(stale-new pass BODY "${V1}" ARGS -DCMAKE_POLICY_DEFAULT_CMP0168=NEW MATCH "ADDED remote-dep")
file(REMOVE_RECURSE "${WORK}/stale-new/lib")
expect(stale-new-lib-deleted pass KEEP stale-new KEEP_BUILD BODY "${V1}" ARGS -DCMAKE_POLICY_DEFAULT_CMP0168=NEW
    MATCH "ADDED remote-dep" NOT_MATCH "does not contain")

# A broken .git (as a half-finished delete leaves it): first-party is used as it is until sync clones it again.
expect(broken pass BODY "${V1}")
file(REMOVE_RECURSE "${WORK}/broken/${CLONE}/.git/objects")
file(REMOVE "${WORK}/broken/${CLONE}/.git/HEAD")
expect(broken-kept pass KEEP broken KEEP_BUILD BODY "${V1}" MATCH "not a working git repository, so it is used as it is"
    "ADDED remote-dep" NOT_MATCH "Populating" "outer-project" "not on the same commit")
expect(broken-sync pass KEEP broken KEEP_BUILD BODY "${V1}" ARGS ${SYNC} MATCH "deleting it and cloning again" "ADDED remote-dep")
git_out("${WORK}/broken/${CLONE}" head describe --tags)
check(broken-sync "${head}" "^v1$")
expect(broken-3rd pass BODY "${V3RD1}")
file(REMOVE "${WORK}/broken-3rd/lib/third-party/Dep/.git/HEAD")
expect(broken-3rd-again pass KEEP broken-3rd KEEP_BUILD BODY "${V3RD1}" MATCH "deleting it and cloning again" "ADDED remote-dep")

# Sync checks out the configured ref with git and keeps local work; a new build folder must not make it re-clone.
expect(keep pass BODY "${V1}")
set(clone "${WORK}/keep/${CLONE}")
run_git("${clone}" switch -q -c work)
file(WRITE "${clone}/mine.txt" "mine\n")
run_git("${clone}" add mine.txt)
run_git("${clone}" commit -q -m local-only)
file(WRITE "${clone}/stashed.txt" "stashed\n")
run_git("${clone}" add stashed.txt)
run_git("${clone}" stash -q)
expect(keep-warn pass KEEP keep BODY "${V2}" MATCH "not on the same commit" "-DIDI_SYNC_DEPENDENCIES=ON" NOT_MATCH "Synced")
expect(keep-sync pass KEEP keep BODY "${V2}" ARGS ${SYNC} MATCH "Synced dependency 'dep' to v2" NOT_MATCH "Populating")
git_out("${clone}" head describe --tags)
check(keep-sync-head "${head}" "^v2$")
git_out("${clone}" branches branch --list work)
check(keep-sync-branch "${branches}" "work")
git_out("${clone}" stashes stash list)
check(keep-sync-stash "${stashes}" ".")

# Sync to a branch name: the local branch is checked out and fast-forwarded; local commits on it stay.
expect(keep-branch pass KEEP keep KEEP_BUILD BODY "${ADD}" ARGS ${SYNC} MATCH "Synced dependency 'dep' to master")
git_out("${clone}" current branch --show-current)
check(keep-branch "${current}" "^master$")
file(WRITE "${clone}/ahead.txt" "ahead\n")
run_git("${clone}" add ahead.txt)
run_git("${clone}" commit -q -m ahead)
expect(keep-branch-ahead pass KEEP keep KEEP_BUILD BODY "${ADD}" ARGS ${SYNC} MATCH "Synced dependency 'dep' to master")
git_out("${clone}" log log -1 --format=%s)
check(keep-branch-ahead "${log}" "^ahead$")

# Sync refuses what it would lose.
file(WRITE "${clone}/dirty.txt" "dirty\n")
expect(sync-dirty fail KEEP keep KEEP_BUILD BODY "${V1}" ARGS ${SYNC} MATCH "uncomitted or untracked files")
file(REMOVE "${clone}/dirty.txt")
run_git("${clone}" checkout -q --detach v1)
file(WRITE "${clone}/lost.txt" "lost\n")
run_git("${clone}" add lost.txt)
run_git("${clone}" commit -q -m detached-only)
expect(sync-detached fail KEEP keep KEEP_BUILD BODY "${V2}" ARGS ${SYNC} MATCH "no branch or tag holds")

# Third-party follows the configuration by itself, with the same git sync.
expect(third pass BODY "${V3RD1}")
expect(third-moved pass KEEP third BODY "${V3RD2}" MATCH "Synced dependency 'Dep' to v2" NOT_MATCH "Populating")
git_out("${WORK}/third/lib/third-party/Dep" head describe --tags)
check(third-moved "${head}" "^v2$")

file(REMOVE_RECURSE "${WORK}")
