#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Tests FETCHCONTENT_SOURCE_DIR_<NAME> in idi_add_dependency.cmake and idi_get_dependency_source_dir().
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
        WORKING_DIRECTORY "${dir}" OUTPUT_QUIET COMMAND_ERROR_IS_FATAL ANY)
endfunction()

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
make_repo("${WORK}/remote/outer" remote-outer
    "idi_add_first_party_dependency(dep \"${WORK}/remote/dep\" master)")
write_dependency("${WORK}/local dep" local-dep) # on purpose: a space in the path, and not a git repository
write_dependency("${WORK}/opt-dep" "opt \${OPT_A}")

# expect(<name> <pass|fail> MATCH <regex>... NOT_MATCH <regex>... ARGS <cmake args>... BODY <code>)
# KEEP reuses the project of an earlier test, so its lib/ folder is still there.
function(expect name outcome)
    cmake_parse_arguments(T "" "BODY;KEEP" "MATCH;NOT_MATCH;ARGS" ${ARGN})
    set(dir "${WORK}/${name}")
    if(T_KEEP)
        set(dir "${WORK}/${T_KEEP}")
        file(REMOVE_RECURSE "${dir}/build")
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

file(REMOVE_RECURSE "${WORK}")
