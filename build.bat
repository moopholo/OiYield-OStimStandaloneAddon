@echo off
setlocal
rem ============================================================
rem  OStim Defeat - compile script (double-click to run)
rem  Compiles the Papyrus scripts and copies the results into
rem  the game folder so the Creation Kit and the game can see them.
rem ============================================================

rem --- Game folder --------------------------------------------------------------
rem EDIT THIS ONE LINE if your Skyrim Special Edition is installed somewhere else.
set "GAME=C:\Program Files (x86)\Steam\steamapps\common\Skyrim Special Edition"

rem If the path above is not valid, try to auto-detect it from the registry so the
rem script works on other machines without editing (for open-source contributors).
if not exist "%GAME%\Papyrus Compiler\PapyrusCompiler.exe" (
    for /f "tokens=3,*" %%A in ('reg query "HKLM\SOFTWARE\WOW6432Node\Bethesda Softworks\Skyrim Special Edition" /v "Installed Path" 2^>nul ^| find "REG_SZ"') do set "GAME=%%B"
)

set "PROJ=%~dp0"
set "COMPILER=%GAME%\Papyrus Compiler\PapyrusCompiler.exe"
rem Import order matters: project first, then SkyUI SDK, then SKSE/OStim
rem extended sources (Data\Scripts\Source), then vanilla CK + Acheron
rem sources (Data\Source\Scripts, which also holds the flags file).
rem SDK\OStim holds compile-only header stubs (e.g. OActor) that shadow OStim's real scripts
rem whose full source pulls in absent dependencies (nioverride/SkyUI input). Must come before
rem the game's Data\Scripts\Source so the stub wins at compile time. Not shipped to the game.
set "IMPORTS=%PROJ%Source\Scripts;%PROJ%SDK\SkyUI;%PROJ%SDK\OStim;%GAME%\Data\Scripts\Source;%GAME%\Data\Source\Scripts"
set "OUT=%PROJ%Scripts"

if not exist "%COMPILER%" (
    echo ERROR: PapyrusCompiler.exe not found. Is the Creation Kit installed?
    pause
    exit /b 1
)
if not exist "%OUT%" mkdir "%OUT%"

rem The Papyrus compiler does not reliably set the exit code, so we check that
rem each .pex was actually produced. Delete stale outputs first.
if exist "%OUT%\OStimDefeat_Main.pex" del "%OUT%\OStimDefeat_Main.pex"
if exist "%OUT%\OStimDefeat_MCM.pex" del "%OUT%\OStimDefeat_MCM.pex"

echo Compiling OStimDefeat_Main.psc ...
"%COMPILER%" "%PROJ%Source\Scripts\OStimDefeat_Main.psc" -f="TESV_Papyrus_Flags.flg" -i="%IMPORTS%" -o="%OUT%" -op
if not exist "%OUT%\OStimDefeat_Main.pex" goto :failed

echo Compiling OStimDefeat_MCM.psc ...
"%COMPILER%" "%PROJ%Source\Scripts\OStimDefeat_MCM.psc" -f="TESV_Papyrus_Flags.flg" -i="%IMPORTS%" -o="%OUT%" -op
if not exist "%OUT%\OStimDefeat_MCM.pex" goto :failed

echo Copying compiled scripts into the game ...
copy /Y "%OUT%\OStimDefeat_Main.pex" "%GAME%\Data\Scripts\" >nul
copy /Y "%OUT%\OStimDefeat_MCM.pex" "%GAME%\Data\Scripts\" >nul
copy /Y "%PROJ%Source\Scripts\OStimDefeat_Main.psc" "%GAME%\Data\Source\Scripts\" >nul
copy /Y "%PROJ%Source\Scripts\OStimDefeat_MCM.psc" "%GAME%\Data\Source\Scripts\" >nul

echo.
echo ============================================
echo  SUCCESS - scripts compiled and installed.
echo  You can now attach them in the Creation Kit.
echo ============================================
pause
exit /b 0

:failed
echo.
echo ============================================
echo  COMPILE FAILED - read the error text above.
echo  (Copy it to Claude to get it fixed.)
echo ============================================
pause
exit /b 1
