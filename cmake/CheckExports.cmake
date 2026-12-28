execute_process(COMMAND "${DUMPBIN}" /nologo /exports "${DLL}"
    OUTPUT_VARIABLE symbols COMMAND_ERROR_IS_FATAL ANY)
foreach(symbol IN ITEMS start_mod uninstall_mod)
    if(NOT symbols MATCHES "[ \t]${symbol}([ \t\r\n]|$)")
        message(FATAL_ERROR "Missing UE4SS entry point: ${symbol}")
    endif()
endforeach()
