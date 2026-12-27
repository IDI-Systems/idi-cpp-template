#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Default build type. With a single-config generator (Makefiles, Ninja) and no CMAKE_BUILD_TYPE, CMake compiles without
# optimisation, debug info or NDEBUG, and any dependency may pick a type for the whole build instead (opus does).
# The framework picks one first, before any dependency is added.
#
# Variables (set in platform-options.cmake or platform-config.cmake, or with -D):
#   IDICMAKE_DEFAULT_BUILD_TYPE  - type to use when none is given (default: Release, or Debug for IDICMAKE_SANITIZERS
#                                  builds so assertions stay on); set it to "" to leave CMAKE_BUILD_TYPE alone
#
# A type that is already set always wins (-DCMAKE_BUILD_TYPE, the CMAKE_BUILD_TYPE environment variable, a preset, a
# hook, CODE_COVERAGE). Does nothing with multi-config generators (Visual Studio, Xcode, Ninja Multi-Config), where
# --config picks the type, nor as a subproject, where the parent project decides. MSVC with Ninja or NMake stays Debug:
# CMake itself sets that in project(), so there is a type already.
#
# Runs before cmake-hooks/pre-options.cmake and post-options.cmake: a project that turns IDICMAKE_SANITIZERS on there
# gets Release unless it also sets IDICMAKE_DEFAULT_BUILD_TYPE in platform-options.cmake.
#

include_guard(GLOBAL)

# Called by the framework from idi_init(), after project() and before the options, dependencies and src/.
function(idi_build_type_setup)
    get_property(_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
    if(IDICMAKE_IS_SUBDIRECTORY OR _multi_config OR NOT "${CMAKE_BUILD_TYPE}" STREQUAL "")
        return()
    endif()

    if(DEFINED IDICMAKE_DEFAULT_BUILD_TYPE)
        set(_type "${IDICMAKE_DEFAULT_BUILD_TYPE}")
    elseif(NOT "${IDICMAKE_SANITIZERS}" STREQUAL "")
        set(_type Debug)
    else()
        set(_type Release)
    endif()
    if(_type STREQUAL "")
        return()
    endif()

    # FORCE: project() has already made an empty cache entry. Only reached when there is no value to lose.
    set(CMAKE_BUILD_TYPE "${_type}" CACHE STRING "Build type (default from IDICMAKE_DEFAULT_BUILD_TYPE)" FORCE)
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS Debug Release RelWithDebInfo MinSizeRel)
    message(STATUS "[${IDICMAKE_PROJECT_NAME}] No CMAKE_BUILD_TYPE given, using ${_type}")
endfunction()
