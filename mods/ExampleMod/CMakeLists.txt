add_library(ExampleMod SHARED src/dllmain.cpp)
target_compile_features(ExampleMod PRIVATE cxx_std_23)
target_link_libraries(ExampleMod PRIVATE UE4SS)
if(BUILD_TESTING)
    find_program(DUMPBIN dumpbin REQUIRED)
    add_custom_target(ExampleModTests DEPENDS ExampleMod)
    add_test(NAME ExampleMod.Exports
        COMMAND "${CMAKE_COMMAND}" "-DDUMPBIN=${DUMPBIN}" "-DDLL=$<TARGET_FILE:ExampleMod>"
            -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/exports.cmake")
endif()
