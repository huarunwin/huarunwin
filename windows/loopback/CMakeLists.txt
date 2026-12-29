add_executable(HuarunWinLoopback WIN32 main.cpp loopback.rc)
apply_standard_settings(HuarunWinLoopback)
# The embedded entry point invokes this file name via the Windows runas verb.
set_target_properties(HuarunWinLoopback PROPERTIES OUTPUT_NAME "EnableLoopback")
target_compile_options(HuarunWinLoopback PRIVATE /utf-8)
target_compile_definitions(HuarunWinLoopback PRIVATE NOMINMAX)
target_link_libraries(HuarunWinLoopback PRIVATE advapi32 comctl32 shlwapi OneCoreUAP)
