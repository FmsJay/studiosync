@echo off
rem The 2026-11-30 Mac crash's native test (tests/aoocrash_test.cpp: an AOO source and sink, malformed packets, a sink processing on
rem another thread; docs/rt/rt-aoocrash.md): builds aoocrash_test.exe in %TEMP% and runs it. The libraries come from
rem extension\third_party\build_windows.cmd (delete extension\third_party\build\ after an AOO patch). macOS/Linux: the CI's lines.
rem (No ASan here: VS 2019 Build Tools on JAMES-MAIN lack its runtime, clang_rt.asan_dynamic_runtime_thunk.)
setlocal
call "C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul 2>nul
set TP=%~dp0..\extension\third_party
set OUT=%TEMP%\ss_aoocrash_test
if not exist "%OUT%" mkdir "%OUT%"
if not exist "%TP%\build\studiosync_deps-x64.lib" call "%TP%\build_windows.cmd" || exit /b 1
cl /nologo /O2 /EHsc /MT /W3 /std:c++17 /D_CRT_SECURE_NO_WARNINGS /I"%TP%\aoo\include" /Fo"%OUT%\\" /Fe"%OUT%\aoocrash_test.exe" "%~dp0aoocrash_test.cpp" /link "%TP%\build\studiosync_deps-x64.lib" ws2_32.lib advapi32.lib >"%OUT%\build.txt"
if errorlevel 1 (type "%OUT%\build.txt" & exit /b 1)
"%OUT%\aoocrash_test.exe"
