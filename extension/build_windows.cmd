@echo off
rem Builds the menu extension for 64-bit Windows: reaper_studiosync-x64.dll, and with "reapersona" as the argument reaper_reapersona-x64.dll.
rem Needs the REAPER SDK (github.com/justinfrankel/reaper-sdk, its sdk folder) and MSVC (Visual Studio Build Tools). SDK path: REAPER_SDK, or the default below.
rem StudioSync's also has the direct link (direct.cpp, sockets: ws2_32), the web UI server (webui.cpp), signed updates (sign.cpp: bcrypt, by its #pragma) and the Hop plug-in's end (hop.cpp, plugin/hop_shm.h). DLL_OUT: another file name, for a build while REAPER holds the DLL.
rem And the web UI docked in REAPER (webui_dock.cpp): WebView2's static loader, third_party\webview2 (no WebView2Loader.dll to ship), and what it needs: ole32, shell32, advapi32.
rem And the Hop's network leg (hopnet.cpp, on live audio's socket). And live audio (rtaudio.cpp): AOO and Opus from third_party, built once by third_party\build_windows.cmd into a static library (advapi32: AOO's clock). (James, rt)
rem And the connection without Tailscale (nat.cpp): libjuice and Monocypher from third_party, built once the same way into studiosync_nat3-x64.lib.
rem And the StudioSync window's icon (studiosync.rc, studiosync.ico: rt-ui8), compiled by rc into studiosync.res and linked in.
setlocal
if "%REAPER_SDK%"=="" set REAPER_SDK=J:\Portable Workstation\DAW\Extensions\reaper-sdk\sdk
set NAME=studiosync
set DEF=
set SRC=reaper_menu.cpp direct.cpp direct_audio.cpp sign.cpp webui.cpp webui_dock.cpp hop.cpp hopnet.cpp rtaudio.cpp nat.cpp audience.cpp remotectl.cpp
set LIBS=third_party\webview2\x64\WebView2LoaderStatic.lib ole32.lib shell32.lib advapi32.lib
set RT=/Ithird_party\aoo /Ithird_party\aoo\include /Ithird_party\opus\include
set RTLIB=third_party\build\studiosync_deps-x64.lib third_party\build\studiosync_nat3-x64.lib
set RES=studiosync.res
if /i "%1"=="reapersona" (set NAME=reapersona& set DEF=/DREAPERSONA& set SRC=reaper_menu.cpp& set LIBS=& set RT=& set RTLIB=& set RES=)
set OUT=reaper_%NAME%-x64.dll
if not "%DLL_OUT%"=="" set OUT=%DLL_OUT%
call "C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul 2>nul
cd /d "%~dp0"
rem (rebuild the deps when any vendored AOO/Opus source is newer than the library: on 11-30 a stale library from an earlier build was linked
rem  and a release DLL nearly shipped the old AOO, without rt-aoocrash's fix. After a fresh checkout every source looks newer: one rebuild.)
if not "%RTLIB%"=="" powershell -NoProfile -Command "$l = Get-Item 'third_party\build\studiosync_deps-x64.lib' -ErrorAction SilentlyContinue; if ($l -and (Get-ChildItem 'third_party\aoo','third_party\opus' -Recurse -File | Where-Object { $_.LastWriteTime -gt $l.LastWriteTime } | Select-Object -First 1)) { Remove-Item 'third_party\build\studiosync_deps-x64.lib','third_party\build\studiosync_nat3-x64.lib' -ErrorAction SilentlyContinue; 'deps older than their sources: rebuilding' }"
if not "%RTLIB%"=="" if not exist third_party\build\studiosync_deps-x64.lib call third_party\build_windows.cmd || exit /b 1
if not "%RTLIB%"=="" if not exist third_party\build\studiosync_nat3-x64.lib call third_party\build_windows.cmd || exit /b 1
if not "%RES%"=="" rc /nologo /fo %RES% studiosync.rc || exit /b 1
cl /nologo /LD /O2 /EHsc /MT /GS- /W3 /DWIN32 /D_WINDOWS /D_USRDLL /D_CRT_SECURE_NO_WARNINGS %DEF% /I"%REAPER_SDK%" %RT% %SRC% /link /OUT:%OUT% user32.lib ws2_32.lib %LIBS% %RTLIB% %RES%
set ERR=%ERRORLEVEL%
del /q reaper_menu.obj direct.obj direct_audio.obj sign.obj webui.obj webui_dock.obj hop.obj hopnet.obj rtaudio.obj nat.obj audience.obj remotectl.obj reaper_menu.lib reaper_menu.exp reaper_%NAME%-x64.lib reaper_%NAME%-x64.exp studiosync.res 2>nul
exit /b %ERR%
