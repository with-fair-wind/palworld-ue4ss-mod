if(NOT CLANG_FORMAT)
    message(FATAL_ERROR "RunClangFormat.cmake: CLANG_FORMAT is not set")
endif()
if(NOT GIT_EXECUTABLE)
    message(FATAL_ERROR "RunClangFormat.cmake: GIT_EXECUTABLE is not set")
endif()
if(NOT SOURCE_DIR)
    message(FATAL_ERROR "RunClangFormat.cmake: SOURCE_DIR is not set")
endif()
if(NOT MODE STREQUAL "fix" AND NOT MODE STREQUAL "check")
    message(FATAL_ERROR "RunClangFormat.cmake: MODE must be 'fix' or 'check'")
endif()

file(READ "${PROFILE}" profile_json)
string(JSON count LENGTH "${profile_json}" mods)
math(EXPR last "${count} - 1")
set(paths framework/include tests/framework_tests.cpp)
foreach(i RANGE 0 ${last})
    string(JSON mod MEMBER "${profile_json}" mods ${i})
    if(PROFILE MATCHES "/examples/")
        get_filename_component(example_dir "${PROFILE}" DIRECTORY)
        file(RELATIVE_PATH example_path "${SOURCE_DIR}" "${example_dir}")
        list(APPEND paths "${example_path}")
    else()
        list(APPEND paths "mods/${mod}")
    endif()
endforeach()
execute_process(COMMAND "${GIT_EXECUTABLE}" -C "${SOURCE_DIR}" -c core.quotepath=false
    ls-files -- ${paths} OUTPUT_VARIABLE tracked COMMAND_ERROR_IS_FATAL ANY)
string(REPLACE "\n" ";" tracked "${tracked}")
foreach(path IN LISTS tracked)
    if(path MATCHES "\\.(c|cc|cpp|cxx|h|hpp|hxx|inl)$" AND EXISTS "${SOURCE_DIR}/${path}")
        list(APPEND MODFW_FORMAT_ABS_FILES "${SOURCE_DIR}/${path}")
    endif()
endforeach()

if(NOT MODFW_FORMAT_ABS_FILES)
    message(STATUS "No tracked C/C++ files under mods/; nothing to format.")
    return()
endif()

if(MODE STREQUAL "fix")
    execute_process(
        COMMAND "${CLANG_FORMAT}" -i --style=file ${MODFW_FORMAT_ABS_FILES}
        COMMAND_ERROR_IS_FATAL ANY
    )
else()
    execute_process(
        COMMAND "${CLANG_FORMAT}" --dry-run --Werror --style=file
            ${MODFW_FORMAT_ABS_FILES}
        COMMAND_ERROR_IS_FATAL ANY
    )
endif()
