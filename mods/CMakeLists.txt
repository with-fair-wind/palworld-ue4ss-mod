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
add_dependencies(game-check game-mods game-tests)
if(TARGET format-check)
    add_dependencies(game-check format-check)
else()
    add_custom_target(require-format
        COMMAND "${CMAKE_COMMAND}" -E echo "Install clang-format and configure again."
        COMMAND "${CMAKE_COMMAND}" -E false)
    add_dependencies(game-check require-format)
endif()

set(profile_args "-Droot=${root}" "-Dbuild=${CMAKE_BINARY_DIR}" "-DUE4SS_GAME=${UE4SS_GAME}")
foreach(mod IN LISTS game_mods)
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
    add_custom_target("package-${mod}"
        COMMAND "${CMAKE_COMMAND}" ${profile_args} "-Dmod=${mod}" "-Ddll=$<TARGET_FILE:${mod}>"
            "-Dversion_expected=${version}" "-Drevision_expected=${framework_commit}"
            -P "${root}/cmake/Package.cmake"
        DEPENDS game-check "${mod}" VERBATIM)
    add_dependencies(package-mod "package-${mod}")
    file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/objects-${mod}.txt"
        CONTENT "$<JOIN:$<TARGET_OBJECTS:${mod}>,\n>\n")
    file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/deployment-${mod}.json" CONTENT
        "{\"game\":\"${UE4SS_GAME}\",\"commit\":\"${framework_commit}\",\"runtimeDll\":\"$<TARGET_FILE:UE4SS>\",\"modDll\":\"$<TARGET_FILE:${mod}>\"}\n")
endforeach()
# Framework coverage cannot substitute for a missing mod test.
ue4ss_add_test(ModFrameworkTests Framework.Common "${CMAKE_SOURCE_DIR}/tests/framework_tests.cpp")
get_property(expected GLOBAL PROPERTY MODFW_TEST_NAMES)
file(WRITE "${CMAKE_BINARY_DIR}/modfw-tests.txt" "${expected}")
include("${root}/cmake/Delivery.cmake")
