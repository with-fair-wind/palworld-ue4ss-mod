include("${CMAKE_SOURCE_DIR}/cmake/Mod.cmake")
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/$<CONFIG>/bin")
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/$<CONFIG>/lib")
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/$<CONFIG>/lib")
add_library(modfw INTERFACE)
target_include_directories(modfw INTERFACE "${CMAKE_SOURCE_DIR}/framework/include")
add_custom_target(game-mods)
add_custom_target(game-tests)
add_custom_target(package-mod)
add_custom_target(game-check
    COMMAND "${CMAKE_COMMAND}" "-DCTEST=${CMAKE_CTEST_COMMAND}" "-DBUILD=${CMAKE_BINARY_DIR}"
        -P "${CMAKE_SOURCE_DIR}/cmake/CheckTests.cmake"
    USES_TERMINAL VERBATIM)
add_dependencies(game-check game-tests)
if(TARGET format-check)
    add_dependencies(game-check format-check)
else()
    add_custom_target(require-format
        COMMAND "${CMAKE_COMMAND}" -E echo "Install clang-format and configure again."
        COMMAND "${CMAKE_COMMAND}" -E false)
    add_dependencies(game-check require-format)
endif()

string(JSON count LENGTH "${game_json}" mods)
math(EXPR last "${count} - 1")
foreach(i RANGE 0 ${last})
    string(JSON mod MEMBER "${game_json}" mods ${i})
    string(JSON version GET "${game_json}" mods "${mod}")
    get_property(before GLOBAL PROPERTY MODFW_TEST_NAMES)
    if(example_profile)
        add_subdirectory("${game_dir}" "${mod}")
    else()
        add_subdirectory("${mod}")
    endif()
    get_property(after GLOBAL PROPERTY MODFW_TEST_NAMES)
    if(BUILD_TESTING AND "${before}" STREQUAL "${after}")
        message(FATAL_ERROR "No tests registered by ${mod}. Register a test or check its exports.")
    endif()
    file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/objects-${mod}.txt"
        CONTENT "$<JOIN:$<TARGET_OBJECTS:${mod}>,\n>\n")
    file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/deployment-${mod}.json" CONTENT
        "{\"game\":\"${UE4SS_GAME}\",\"runtimeDll\":\"$<TARGET_FILE:UE4SS>\",\"modDll\":\"$<TARGET_FILE:${mod}>\"}\n")
    add_custom_target("package-${mod}"
        COMMAND "${FRAMEWORK_PWSH}" -NoProfile -File "${CMAKE_SOURCE_DIR}/scripts/package.ps1"
            -Game "${UE4SS_GAME}" -Mod "${mod}" -Version "${version}" -Revision "${framework_commit}"
            -Dll "$<TARGET_FILE:${mod}>" -Out "${CMAKE_BINARY_DIR}/packages"
        DEPENDS "${mod}" VERBATIM)
    add_dependencies("package-${mod}" game-check)
    add_dependencies(package-mod "package-${mod}")
endforeach()
# Framework coverage cannot substitute for a missing mod test.
ue4ss_add_test(ModFrameworkTests Framework.Common "${CMAKE_SOURCE_DIR}/tests/framework_tests.cpp")
get_property(expected GLOBAL PROPERTY MODFW_TEST_NAMES)
file(WRITE "${CMAKE_BINARY_DIR}/modfw-tests.txt" "${expected}")
# Delivery is opt-in. A verified deployment consumes an existing receipt without rebuilding.
string(JSON delivery ERROR_VARIABLE no_delivery GET "${game_json}" delivery)
if(NOT no_delivery)
    string(JSON prefix ERROR_VARIABLE missing_prefix GET "${game_json}" environment)
    if(missing_prefix)
        string(TOUPPER "${UE4SS_GAME}" prefix)
    endif()
    set(${prefix}_INSTALL_DIR "$ENV{${prefix}_INSTALL_DIR}" CACHE PATH "Game installation root")
    set(deploy_args -Game "${UE4SS_GAME}" -BuildDirectory "${CMAKE_BINARY_DIR}")
    if(${prefix}_INSTALL_DIR)
        list(APPEND deploy_args -InstallDirectory "${${prefix}_INSTALL_DIR}")
    endif()
    if(delivery STREQUAL "existing-runtime")
        set(${prefix}_UE4SS_DIR "" CACHE PATH "Override the UE4SS directory")
        if(${prefix}_UE4SS_DIR)
            list(APPEND deploy_args -RuntimeDirectory "${${prefix}_UE4SS_DIR}")
        endif()
    else()
        add_custom_target(package-runtime
            COMMAND "${FRAMEWORK_PWSH}" -NoProfile -File "${CMAKE_SOURCE_DIR}/scripts/package.ps1"
                -Game "${UE4SS_GAME}" -Runtime -BuildDirectory "${CMAKE_BINARY_DIR}"
            USES_TERMINAL VERBATIM)
        add_dependencies(package-runtime game-check)
    endif()
    add_custom_target(deploy
        COMMAND "${FRAMEWORK_PWSH}" -NoProfile -File "${CMAKE_SOURCE_DIR}/mod.ps1" deploy ${deploy_args}
        USES_TERMINAL VERBATIM)
    if(delivery STREQUAL "existing-runtime")
        add_dependencies(deploy game-mods)
    endif()
    string(JSON alias ERROR_VARIABLE no_alias GET "${game_json}" deployAlias)
    if(NOT no_alias)
        add_custom_target("${alias}" DEPENDS deploy)
    endif()
endif()
