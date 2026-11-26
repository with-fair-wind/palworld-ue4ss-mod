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
foreach(i RANGE 0 ${last})
    string(JSON mod MEMBER "${profile_json}" mods ${i})
    file(GLOB_RECURSE files LIST_DIRECTORIES false
        "${SOURCE_DIR}/mods/${mod}/*.c" "${SOURCE_DIR}/mods/${mod}/*.cc" "${SOURCE_DIR}/mods/${mod}/*.cpp" "${SOURCE_DIR}/mods/${mod}/*.cxx"
        "${SOURCE_DIR}/mods/${mod}/*.h" "${SOURCE_DIR}/mods/${mod}/*.hpp" "${SOURCE_DIR}/mods/${mod}/*.hxx" "${SOURCE_DIR}/mods/${mod}/*.inl")
    list(APPEND PALWORLD_FORMAT_ABS_FILES ${files})
endforeach()

if(NOT PALWORLD_FORMAT_ABS_FILES)
    message(STATUS "No tracked C/C++ files under mods/; nothing to format.")
    return()
endif()

if(MODE STREQUAL "fix")
    execute_process(
        COMMAND "${CLANG_FORMAT}" -i --style=file ${PALWORLD_FORMAT_ABS_FILES}
        COMMAND_ERROR_IS_FATAL ANY
    )
else()
    execute_process(
        COMMAND "${CLANG_FORMAT}" --dry-run --Werror --style=file
            ${PALWORLD_FORMAT_ABS_FILES}
        COMMAND_ERROR_IS_FATAL ANY
    )
endif()
