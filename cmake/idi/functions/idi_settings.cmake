#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# Cache entries from the settings list (cmake/idi/settings.cmake) and the idi-help target.
#
#   idi_declare_setting(<name> [AS <variable>] [VALUE <default>])
#       Declares the cache entry of a CACHE or PROJECT setting with the list's type, docstring and
#       default (VALUE overrides the default, AS names the real variable, e.g. MYLIB_BUILD_TESTS for
#       <P>_BUILD_TESTS). Never FORCEs: an existing cache entry keeps its value (one passed with -D only
#       gets its type and docstring), and a normal variable the consumer set is left alone, with no
#       cache entry created.
#
#   idi_help_setup()
#       Top-level builds: adds the idi-help target (skipped if a target of that name exists) and a
#       one-line hint. Does nothing as a subproject.
#

include_guard(GLOBAL)

include("${CMAKE_CURRENT_LIST_DIR}/../settings.cmake")

cmake_path(SET _idi_help_script NORMALIZE "${CMAKE_CURRENT_LIST_DIR}/../tools/help.cmake")
set_property(GLOBAL PROPERTY _IDICMAKE_HELP_SCRIPT "${_idi_help_script}")
unset(_idi_help_script)

function(idi_declare_setting name)
    cmake_parse_arguments(PARSE_ARGV 1 _d "" "AS;VALUE" "")
    set(_var "${name}")
    if(_d_AS)
        set(_var "${_d_AS}")
    endif()
    get_property(_type GLOBAL PROPERTY "IDICMAKE_SETTING_TYPE_${name}")
    get_property(_doc GLOBAL PROPERTY "IDICMAKE_SETTING_DOC_${name}")
    get_property(_value GLOBAL PROPERTY "IDICMAKE_SETTING_DEFAULT_${name}")
    if(DEFINED _d_VALUE)
        set(_value "${_d_VALUE}")
    endif()
    if(_type STREQUAL "" OR _type STREQUAL "LIST")
        set(_type STRING)
    endif()
    # A normal variable (set by a consumer before add_subdirectory) wins: don't create a cache entry.
    if(DEFINED ${_var} AND NOT DEFINED CACHE{${_var}})
        return()
    endif()
    set(${_var} "${_value}" CACHE ${_type} "${_doc}")
endfunction()

function(idi_help_setup)
    if(IDICMAKE_IS_SUBDIRECTORY OR TARGET idi-help)
        return()
    endif()
    get_property(_script GLOBAL PROPERTY _IDICMAKE_HELP_SCRIPT)
    add_custom_target(idi-help
        COMMAND "${CMAKE_COMMAND}" "-DBUILD_DIR=${CMAKE_BINARY_DIR}" -P "${_script}"
        USES_TERMINAL
        VERBATIM)
    message(STATUS "[${IDICMAKE_PROJECT_NAME}] Settings and actions: cmake --build <build> --target idi-help (or cmake/idi/tools/help.sh)")
endfunction()

# Plain variables before 6.8.0, declared here so cmake -LAH, ccmake and cmake-gui show them.
idi_declare_setting(IDI_SYNC_DEPENDENCIES)
