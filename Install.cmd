@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
echo Vicki-VODKA 1.1.0 for VODKA 0.9.1 and 0.9.2
echo.
echo   1   Character and wardrobe only. Keep the original voices.
echo   2   Character, wardrobe and full dialogue. No build tools needed.
echo   Q   Quit
echo.
echo Setup downloads 562 MB from the original Vicki Love release on git.gtahub.st.
echo Option 2 creates a separate core from your copy of vodka.exe.
echo Your original core and launcher settings stay in place.
choice /c 12Q /n /m "Choose 1, 2 or Q: "
if errorlevel 3 goto quit
if errorlevel 2 goto full
if not errorlevel 1 goto quit
set "mode=-VisualOnly"
goto install
:full
set "mode="
:install
set "shell=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "shell=%ProgramFiles%\PowerShell\7\pwsh.exe"
"%shell%" -NoLogo -NoProfile -File "%~dp0Install-Vicki.ps1" %mode%
set "result=%errorlevel%"
if not "%result%"=="0" echo Setup stopped. See README.md for checks and the offline option.
popd
pause
exit /b %result%
:quit
popd
exit /b 0
