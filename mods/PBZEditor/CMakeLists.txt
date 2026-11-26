add_library(PBZEditor SHARED
    src/dllmain.cpp
    src/items/item_runtime.cpp
    src/items/item_ui.cpp)
target_link_libraries(PBZEditor PRIVATE UE4SS)
target_include_directories(PBZEditor PRIVATE inc src)
target_compile_features(PBZEditor PRIVATE cxx_std_23)
target_compile_definitions(PBZEditor PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
target_compile_options(PBZEditor PRIVATE /utf-8)

add_executable(PBZItemTests tests/item_tests.cpp)
target_include_directories(PBZItemTests PRIVATE inc)
target_compile_features(PBZItemTests PRIVATE cxx_std_23)
target_compile_options(PBZItemTests PRIVATE /utf-8)
add_test(NAME PBZItemTests COMMAND PBZItemTests)

# Deployment consumes a verified build receipt. Selecting this target never rebuilds the DLLs.
set(PBZ_INSTALL_DIR "$ENV{PBZ_INSTALL_DIR}" CACHE PATH "Game root containing platform/steam/PBZ.exe")
if(PBZ_INSTALL_DIR)
    add_custom_target(deploy-pbz
        COMMAND "${PBZ_PWSH}" -NoProfile -File "${CMAKE_SOURCE_DIR}/game-configs/PhantomBladeZero/scripts/deploy.ps1"
            -BuildDirectory "${CMAKE_BINARY_DIR}" -InstallDirectory "${PBZ_INSTALL_DIR}"
        USES_TERMINAL VERBATIM)
else()
    add_custom_target(deploy-pbz
        COMMAND "${CMAKE_COMMAND}" -E echo "Configure with -DPBZ_INSTALL_DIR=<game root> before deploying."
        COMMAND "${CMAKE_COMMAND}" -E false VERBATIM)
endif()

add_custom_target(deploy DEPENDS deploy-pbz)
add_custom_target(package-PBZEditor
    COMMAND "${FRAMEWORK_PWSH}" -NoProfile -File "${game_dir}/scripts/package.ps1" -BuildDirectory "${CMAKE_BINARY_DIR}"
    USES_TERMINAL VERBATIM)
