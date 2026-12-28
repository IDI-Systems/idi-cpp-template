/**
 * @author Cliff Foster (Nou) <cliff@idi-systems.com>
 *
 * @copyright Copyright (c) 2026 International Development & Integration Systems LLC
 *
 * Uses the shared library the way an installed consumer does: public headers and the library file only.
 */
#include "@PROJECT_NAME@/public/version.h"

#include <cstdio>

int main() {
    const auto version_major = @__idi_c_namespace@_get_version_major();
    const auto version_minor = @__idi_c_namespace@_get_version_minor();
    const auto version_patch = @__idi_c_namespace@_get_version_patch();

    std::printf("%u.%u.%u\n", version_major, version_minor, version_patch);
    return 0;
}
