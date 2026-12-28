# Links only <project>_public, so it checks that the exported API works without the project's internals.
# Shared builds only; run by ctest.
if(IDICMAKE_IS_SHARED)
    idi_configure_file(CONFIGURED_FILENAME "${CMAKE_CURRENT_LIST_DIR}/public_api.cpp")
    idi_demo_public("${IDICMAKE_PROJECT_NAME}_demo_public_api" "${CMAKE_CURRENT_LIST_DIR}/public_api.out.cpp" NO_CATCH)
    add_test(NAME "${IDICMAKE_PROJECT_NAME}_demo_public_api" COMMAND "${IDICMAKE_PROJECT_NAME}_demo_public_api")
endif()
