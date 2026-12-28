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
    add_subdirectory("${mod}")
    file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/deployment-${mod}.json" CONTENT
        "{\"game\":\"${UE4SS_GAME}\",\"runtimeDll\":\"$<TARGET_FILE:UE4SS>\",\"modDll\":\"$<TARGET_FILE:${mod}>\"}\n")
    add_custom_target("package-${mod}"
        COMMAND "${CMAKE_COMMAND}" "-DMOD=${mod}" "-DVERSION=${version}"
            "-DGAME=${UE4SS_GAME}" "-DREVISION=${framework_commit}" "-DSOURCE_DIR=${framework_source}"
            "-DDLL=$<TARGET_FILE:${mod}>" "-DOUT=${CMAKE_BINARY_DIR}/packages"
            -P "${CMAKE_SOURCE_DIR}/cmake/PackageMod.cmake"
        DEPENDS "${mod}" VERBATIM)
    add_dependencies("package-${mod}" game-check)
    add_dependencies(package-mod "package-${mod}")
endforeach()
get_property(expected GLOBAL PROPERTY MODFW_TEST_NAMES)
file(WRITE "${CMAKE_BINARY_DIR}/modfw-tests.txt" "${expected}")
include("${game_dir}/delivery.cmake" OPTIONAL)
