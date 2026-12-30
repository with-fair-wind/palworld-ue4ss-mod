if(full_runtime)
    foreach(tool ninja rustc cargo)
        execute_process(COMMAND "${tool}" --version OUTPUT_VARIABLE ${tool}_version
            OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
    endforeach()
    string(REPLACE "\\" "" sdk "$ENV{WindowsSDKVersion}")
    file(WRITE "${CMAKE_BINARY_DIR}/CMakeFiles/toolchain.json"
        "{\"compiler\":\"MSVC\",\"compilerPath\":\"${CMAKE_CXX_COMPILER}\","
        "\"compilerVersion\":\"${CMAKE_CXX_COMPILER_VERSION}\",\"architecture\":\"x64\","
        "\"windowsSdk\":\"${sdk}\",\"cmake\":\"${CMAKE_VERSION}\",\"ninja\":\"${ninja_version}\","
        "\"rustc\":\"${rustc_version}\",\"cargo\":\"${cargo_version}\"}")
    foreach(phase begin finish)
        add_custom_target(release-${phase}
            COMMAND "${CMAKE_COMMAND}" ${profile_args} "-Daction=${phase}" -P "${root}/cmake/Release.cmake"
            VERBATIM USES_TERMINAL)
    endforeach()
    add_dependencies(release-finish game-check UE4SS proxy)
endif()

# Resolve PowerShell only when explicitly requesting Windows delivery.
if(NOT missing_runtime)
    set(MODFW_INSTALL_DIR "" CACHE PATH "Game installation root")
    set(MODFW_RECEIPT "" CACHE FILEPATH "Recovery receipt, only for deploy-restore")
    set(delivery pwsh -NoProfile -File "${root}/tools/Delivery.ps1"
        -ProfileName "${UE4SS_GAME}" -BuildDirectory "${CMAKE_BINARY_DIR}")
    set(location "")
    if(MODFW_INSTALL_DIR)
        list(APPEND location -InstallDirectory "${MODFW_INSTALL_DIR}")
    endif()
    if(full_runtime)
        add_custom_target(package-runtime COMMAND ${delivery} -Action runtime VERBATIM USES_TERMINAL)
        add_custom_target(deploy-install COMMAND ${delivery} -Action install ${location} VERBATIM USES_TERMINAL)
    else()
        set(MODFW_RUNTIME_DIR "" CACHE PATH "Explicit existing UE4SS directory")
        if(MODFW_RUNTIME_DIR)
            list(APPEND location -RuntimeDirectory "${MODFW_RUNTIME_DIR}")
        endif()
    endif()
    add_custom_target(deploy COMMAND ${delivery} -Action deploy ${location} VERBATIM USES_TERMINAL)
    if(NOT full_runtime)
        add_dependencies(deploy game-check)
    endif()
    add_custom_target(deploy-restore COMMAND ${delivery} -Action restore -Receipt "${MODFW_RECEIPT}"
        VERBATIM USES_TERMINAL)
endif()
