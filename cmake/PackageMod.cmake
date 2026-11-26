cmake_minimum_required(VERSION 3.26)
find_package(Git REQUIRED)
execute_process(COMMAND "${GIT_EXECUTABLE}" -C "${SOURCE_DIR}" rev-parse HEAD
    OUTPUT_VARIABLE actual OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
if(NOT actual STREQUAL REVISION)
    message(FATAL_ERROR "UE4SS changed since configure. Use a fresh build directory.")
endif()
execute_process(COMMAND "${GIT_EXECUTABLE}" -C "${SOURCE_DIR}" status --porcelain --ignore-submodules=none
    OUTPUT_VARIABLE dirty OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND "${GIT_EXECUTABLE}" -C "${SOURCE_DIR}" submodule status --recursive
    OUTPUT_VARIABLE revisions COMMAND_ERROR_IS_FATAL ANY)
if(dirty OR revisions MATCHES "(^|\n)[+U-]")
    message(FATAL_ERROR "Package requires clean sources at their selected revisions.")
endif()
set(stage "${OUT}/stage/${MOD}")
file(MAKE_DIRECTORY "${stage}/${MOD}/dlls")
file(COPY_FILE "${DLL}" "${stage}/${MOD}/dlls/main.dll" ONLY_IF_DIFFERENT)
file(WRITE "${stage}/${MOD}/enabled.txt" "")
file(SHA256 "${DLL}" dll_hash)
file(WRITE "${stage}/${MOD}/build-info.json"
    "{\"game\":\"${GAME}\",\"mod\":\"${MOD}\",\"version\":\"${VERSION}\",\"ue4ssCommit\":\"${REVISION}\",\"dllSha256\":\"${dll_hash}\"}\n")
set(archive "${OUT}/${MOD}-v${VERSION}.zip")
execute_process(COMMAND "${CMAKE_COMMAND}" -E tar cf "${archive}.tmp" --format=zip
    "${MOD}/dlls/main.dll" "${MOD}/enabled.txt" "${MOD}/build-info.json"
    WORKING_DIRECTORY "${stage}" COMMAND_ERROR_IS_FATAL ANY)
file(RENAME "${archive}.tmp" "${archive}")
message(STATUS "Packaged ${archive}")
