# Legacy Palworld CMake entry points.
set(PALWORLD_INSTALL_DIR "$ENV{PALWORLD_INSTALL_DIR}" CACHE PATH "Palworld installation root")
set(PALWORLD_UE4SS_DIR "" CACHE PATH "Actual UE4SS working directory (optional explicit override)")
add_custom_target(deploy
    COMMAND "${FRAMEWORK_PWSH}" -NoProfile -File "${CMAKE_SOURCE_DIR}/scripts/deploy.ps1"
        -BuildDirectory "${CMAKE_BINARY_DIR}" -InstallDirectory "${PALWORLD_INSTALL_DIR}"
        -RuntimeDirectory "${PALWORLD_UE4SS_DIR}" -Mod PalworldEditor
    DEPENDS UE4SS PalworldEditor USES_TERMINAL VERBATIM)
add_custom_target(deploy-ue4ss DEPENDS deploy)
