ue4ss_add_mod(PBZEditor
    src/dllmain.cpp
    src/items/item_runtime.cpp
    src/items/item_ui.cpp)
target_include_directories(PBZEditor PRIVATE src)
target_compile_definitions(PBZEditor PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)

ue4ss_add_test(PBZItemTests PBZItemTests tests/item_tests.cpp)

target_link_libraries(PBZEditor PRIVATE modfw::platform)
