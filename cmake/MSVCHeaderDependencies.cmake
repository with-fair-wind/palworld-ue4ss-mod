# CMake's AUTO decoding can corrupt localized /showIncludes output.
# Ninja matches raw bytes, so preserve the compiler's prefix through generation.
set(msvc_probe_dir "${CMAKE_BINARY_DIR}/CMakeFiles/MSVCShowIncludes")
file(MAKE_DIRECTORY "${msvc_probe_dir}")
file(WRITE "${msvc_probe_dir}/msvc_headerdeps_probe.h" "\n")
file(WRITE "${msvc_probe_dir}/probe.c" "#include \"msvc_headerdeps_probe.h\"\n")
foreach(msvc_language IN ITEMS C CXX)
    if(msvc_language STREQUAL "C")
        set(msvc_probe_mode /TC)
    else()
        set(msvc_probe_mode /TP)
    endif()
    execute_process(COMMAND "${CMAKE_${msvc_language}_COMPILER}" /nologo /showIncludes ${msvc_probe_mode} /c probe.c
        WORKING_DIRECTORY "${msvc_probe_dir}" OUTPUT_VARIABLE msvc_probe_output
        ERROR_VARIABLE msvc_probe_error RESULT_VARIABLE msvc_probe_result ENCODING NONE)
    if(NOT msvc_probe_result EQUAL 0 OR NOT msvc_probe_output MATCHES
        "(^|\n)([^\r\n]+)([A-Za-z]:[/\\\\][^\r\n]*[/\\\\]msvc_headerdeps_probe.h)\r?(\n|$)")
        message(FATAL_ERROR "Cannot determine the raw MSVC ${msvc_language} include prefix.")
    endif()
    set(msvc_probe_prefix "${CMAKE_MATCH_2}")
    if(msvc_language STREQUAL "CXX" AND NOT msvc_probe_prefix STREQUAL CMAKE_CL_SHOWINCLUDES_PREFIX)
        message(FATAL_ERROR "C and C++ compilers have different include prefixes.")
    endif()
    set(CMAKE_CL_SHOWINCLUDES_PREFIX "${msvc_probe_prefix}")
endforeach()
file(WRITE "${msvc_probe_dir}/prefix.bin" "${CMAKE_CL_SHOWINCLUDES_PREFIX}")

# Existing .ninja_deps entries survive regeneration, including zero-header records.
if(EXISTS "${CMAKE_BINARY_DIR}/.ninja_deps" AND EXISTS "${CMAKE_BINARY_DIR}/CMakeFiles/rules.ninja")
    file(READ "${CMAKE_BINARY_DIR}/CMakeFiles/rules.ninja" old_rules)
    string(FIND "${old_rules}" "msvc_deps_prefix = ${CMAKE_CL_SHOWINCLUDES_PREFIX}\n" matched_prefix)
    if(matched_prefix EQUAL -1 AND
       (old_rules MATCHES "msvc_deps_prefix =" OR NOT CMAKE_CL_SHOWINCLUDES_PREFIX MATCHES "^Note: including file: *$"))
        message(FATAL_ERROR "Existing Ninja cache used another MSVC include prefix. Preserve it and choose a fresh build directory.")
    endif()
endif()
