#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Tests idi_build_type.cmake: which CMAKE_BUILD_TYPE a configure ends up with.
# Run with: cmake -P cmake/idi/tests/build_type.cmake
# Configures small projects without languages in a temporary folder; no network and no compiler.

cmake_minimum_required(VERSION 3.26)

set(FUNCTIONS "${CMAKE_CURRENT_LIST_DIR}/../functions/idi_build_type.cmake")
cmake_path(NORMAL_PATH FUNCTIONS)
string(RANDOM LENGTH 8 SUFFIX)
if(DEFINED ENV{TMPDIR})
    set(WORK "$ENV{TMPDIR}/idi-build-type-${SUFFIX}")
elseif(DEFINED ENV{TEMP})
    file(TO_CMAKE_PATH "$ENV{TEMP}/idi-build-type-${SUFFIX}" WORK)
else()
    set(WORK "/tmp/idi-build-type-${SUFFIX}")
endif()

# DEP_TYPE stands for a dependency that sets a type when there is none, as opus does.
file(WRITE "${WORK}/src/CMakeLists.txt" "
cmake_minimum_required(VERSION 3.26)
project(build_type_test NONE)
include(\"${FUNCTIONS}\")
idi_build_type_setup()
if(DEP_TYPE AND NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE \${DEP_TYPE} CACHE STRING \"\" FORCE)
endif()
message(STATUS \"RESULT=<\${CMAKE_BUILD_TYPE}>\")
")

set(FAILED 0)
# expect(<name> <build dir> <type> [cmake args...])
function(expect name dir type)
    execute_process(COMMAND "${CMAKE_COMMAND}" -E env --unset=CMAKE_BUILD_TYPE ${TEST_ENV}
            "${CMAKE_COMMAND}" -S "${WORK}/src" -B "${WORK}/${dir}" ${ARGN}
        RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
    if(NOT rc EQUAL 0 OR NOT out MATCHES "RESULT=<${type}>")
        message(SEND_ERROR "FAIL ${name}: expected <${type}>, got (${rc}):\n${out}${err}")
        set(FAILED 1 PARENT_SCOPE)
    else()
        message(STATUS "ok   ${name}")
    endif()
endfunction()

set(SINGLE -G "Unix Makefiles")
find_program(NINJA NAMES ninja ninja-build)
if(NINJA)
    set(SINGLE -G Ninja "-DCMAKE_MAKE_PROGRAM=${NINJA}")
endif()

expect("default is Release" default "Release" ${SINGLE})
expect("kept by a second configure" default "Release")
expect("changed later with -D" default "Debug" -DCMAKE_BUILD_TYPE=Debug)
expect("a change made with -D is kept" default "Debug")
expect("-D wins" given "RelWithDebInfo" ${SINGLE} -DCMAKE_BUILD_TYPE=RelWithDebInfo)
expect("a dependency cannot pick the type" dep "Release" ${SINGLE} -DDEP_TYPE=MinSizeRel)
expect("project default" project "RelWithDebInfo" ${SINGLE} -DIDICMAKE_DEFAULT_BUILD_TYPE=RelWithDebInfo)
expect("empty default turns it off" off "" ${SINGLE} -DIDICMAKE_DEFAULT_BUILD_TYPE=)
expect("sanitizers default to Debug" san "Debug" ${SINGLE} -DIDICMAKE_SANITIZERS=address)
expect("-D wins over the sanitizer default" san_given "Release" ${SINGLE} -DIDICMAKE_SANITIZERS=address -DCMAKE_BUILD_TYPE=Release)
expect("a subproject leaves the parent alone" sub "" ${SINGLE} -DIDICMAKE_IS_SUBDIRECTORY=TRUE)
set(TEST_ENV CFLAGS=-g)
expect("CFLAGS do not turn it off" cflags "Release" ${SINGLE})
unset(TEST_ENV)
if(NINJA)
    expect("multi-config generators are left alone" multi "" -G "Ninja Multi-Config" "-DCMAKE_MAKE_PROGRAM=${NINJA}")
else()
    message(STATUS "skip multi-config generators are left alone (no ninja)")
endif()

file(REMOVE_RECURSE "${WORK}")
if(NOT FAILED)
    message(STATUS "Build type tests passed")
endif()
