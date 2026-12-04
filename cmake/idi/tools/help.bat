@echo off
rem
rem @author Cliff Foster (Nou) <cliff@idi-systems.com>
rem
rem @copyright Copyright (c) 2026 International Development & Integration Systems LLC
rem
rem Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
rem
rem List every setting, action, build target and tool script of the IDI CMake framework (Windows).
rem Part of the IDI CMake framework (cmake/idi/tools).
rem
setlocal EnableExtensions EnableDelayedExpansion

set "HERE=%~dp0"
set "BUILD_ARG="
set "FILTER="

:parse
if "%~1"=="" goto parsed
if /I "%~1"=="-h" goto usage
if /I "%~1"=="--help" goto usage
if "%~1"=="/?" goto usage
if /I "%~1"=="--build-dir" (
    if "%~2"=="" ( echo --build-dir needs a folder & exit /b 2 )
    set "BUILD_ARG=-DBUILD_DIR=%~f2"
    shift & shift & goto parse
)
set "ARG=%~1"
if "!ARG:~0,1!"=="-" (
    echo Unknown option: %~1
    echo Run with --help for usage.
    exit /b 2
)
if defined FILTER ( set "FILTER=!FILTER!;%~1" ) else ( set "FILTER=%~1" )
shift & goto parse

:parsed
where cmake >nul 2>nul || ( echo ERROR: cmake not found on PATH & exit /b 2 )

set "FILTER_ARG="
if defined FILTER set "FILTER_ARG=-DFILTER=!FILTER!"
if defined BUILD_ARG (
    if defined FILTER_ARG (
        cmake "!BUILD_ARG!" "!FILTER_ARG!" -P "%HERE%help.cmake"
    ) else (
        cmake "!BUILD_ARG!" -P "%HERE%help.cmake"
    )
) else (
    if defined FILTER_ARG (
        cmake "!FILTER_ARG!" -P "%HERE%help.cmake"
    ) else (
        cmake -P "%HERE%help.cmake"
    )
)
exit /b %ERRORLEVEL%

:usage
echo Usage: cmake\idi\tools\help.bat [options] [word...]
echo.
echo Lists every user-facing setting (-D options, hook variables, one-shot actions) of the IDI CMake
echo framework by group, then the build targets and tool scripts. Needs no configured project.
echo.
echo Options:
echo   --build-dir DIR   Also show the values in DIR\CMakeCache.txt, for every IDI project in that build
echo   -h, --help, /?    Show this help
echo.
echo Words: only list settings whose name contains one of them, or whose group is one of them
echo (build, project, dependencies, lint, coverage, docs, sanitizers, update, scaffolding, readonly).
echo.
echo Examples:
echo   cmake\idi\tools\help.bat                       (everything)
echo   cmake\idi\tools\help.bat --build-dir build     (with the current values of .\build)
echo   cmake\idi\tools\help.bat sync lint             (IDI_SYNC_DEPENDENCIES and the lint group)
echo.
echo Same as: cmake [-DBUILD_DIR=DIR] [-DFILTER="word;word"] -P cmake\idi\tools\help.cmake
echo In a configured top-level build: cmake --build ^<build^> --target idi-help
exit /b 0
