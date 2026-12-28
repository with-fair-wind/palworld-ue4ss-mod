# Deployment consumes a verified build receipt. Selecting this target never rebuilds the DLLs.
set(PBZ_INSTALL_DIR "$ENV{PBZ_INSTALL_DIR}" CACHE PATH "Game root containing platform/steam/PBZ.exe")
if(PBZ_INSTALL_DIR)
    add_custom_target(deploy-pbz
        COMMAND "${PBZ_PWSH}" -NoProfile -File "${game_dir}/scripts/deploy.ps1"
            -BuildDirectory "${CMAKE_BINARY_DIR}" -InstallDirectory "${PBZ_INSTALL_DIR}"
        USES_TERMINAL VERBATIM)
else()
    add_custom_target(deploy-pbz
        COMMAND "${CMAKE_COMMAND}" -E echo "Configure with -DPBZ_INSTALL_DIR=<game root> before deploying."
        COMMAND "${CMAKE_COMMAND}" -E false VERBATIM)
endif()

add_custom_target(deploy DEPENDS deploy-pbz)
add_custom_target(package-runtime
    COMMAND "${FRAMEWORK_PWSH}" -NoProfile -File "${game_dir}/scripts/package.ps1" -BuildDirectory "${CMAKE_BINARY_DIR}"
    USES_TERMINAL VERBATIM)

add_dependencies(package-runtime game-check)

# Both package types require the same verified PBZ build.
add_custom_target(verify-runtime
    COMMAND "${FRAMEWORK_PWSH}" -NoProfile -File "${game_dir}/scripts/package.ps1"
        -BuildDirectory "${CMAKE_BINARY_DIR}" -VerifyOnly
    VERBATIM)
add_dependencies(verify-runtime game-check PBZEditor)
add_dependencies(package-PBZEditor verify-runtime)
