#!/usr/bin/env bash
#
# @author Cliff Foster (Nou) <cliff@idi-systems.com>
#
# @copyright Copyright (c) 2026 International Development & Integration Systems LLC
#
# Licensed under a modified MIT License, see TEMPLATE_LICENSE for full license details
#
# List every setting, action, build target and tool script of the IDI CMake framework.
# Part of the IDI CMake framework (cmake/idi/tools); updated by the framework updater.
#
set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: cmake/idi/tools/help.sh [options] [word...]

Lists every user-facing setting (-D options, hook variables, one-shot actions) of the IDI CMake
framework by group, then the build targets and tool scripts. Needs no configured project.

Options:
  --build-dir DIR   Also show the values in DIR/CMakeCache.txt, for every IDI project in that build
  -h, --help        Show this help

Words: only list settings whose name contains one of them, or whose group is one of them
(build, project, dependencies, lint, coverage, docs, sanitizers, update, scaffolding, readonly).

Examples:
  cmake/idi/tools/help.sh                       # everything
  cmake/idi/tools/help.sh --build-dir build     # with the current values of ./build
  cmake/idi/tools/help.sh sync lint             # IDI_SYNC_DEPENDENCIES and the lint group

Same as: cmake [-DBUILD_DIR=DIR] [-DFILTER="word;word"] -P cmake/idi/tools/help.cmake
In a configured top-level build: cmake --build <build> --target idi-help
USAGE
}

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARGS=()
FILTER=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build-dir)
            [[ $# -ge 2 ]] || { echo "--build-dir needs a folder" >&2; exit 2; }
            ARGS+=("-DBUILD_DIR=$2"); shift 2 ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
        *) FILTER="${FILTER:+$FILTER;}$1"; shift ;;
    esac
done

if ! command -v cmake >/dev/null 2>&1; then
    echo "ERROR: cmake not found on PATH" >&2
    exit 2
fi

[[ -n "$FILTER" ]] && ARGS+=("-DFILTER=$FILTER")
exec cmake "${ARGS[@]+"${ARGS[@]}"}" -P "$HERE/help.cmake"
