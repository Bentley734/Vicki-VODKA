@echo off
setlocal DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "zip=Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip"
set "sha=8d79bde85079ac71351958f49fc4b3ef0e8b5e10d67c01db6c7ef4ca3af36880"
set "base=https://git.gtahub.st/Apolinario/vicki-love/releases/download/v1.3.1"
if exist "%zip%" goto check
set "tmpdir=vicki-%RANDOM%-%RANDOM%"
mkdir "%tmpdir%" || goto fail
for %%N in (001 002 003 004 005 006 007) do (
  echo Downloading %%N/007
  "%SystemRoot%\System32\curl.exe" --proto "=https" --proto-redir "=https" -fsSL --retry 3 "%base%/%zip%.%%N" -o "%tmpdir%\%%N" || goto fail
)
pushd "%tmpdir%" || goto fail
copy /b 001+002+003+004+005+006+007 "%zip%" >nul || goto fail
call :verify || goto fail
popd
if exist "%zip%" goto fail
move /-Y "%tmpdir%\%zip%" "%zip%" <nul || goto fail
for %%N in (001 002 003 004 005 006 007) do del "%tmpdir%\%%N"
rmdir "%tmpdir%"
:check
call :verify || goto fail
echo Verified %zip%
pause
exit /b 0
:verify
"%SystemRoot%\System32\certutil.exe" -hashfile "%zip%" SHA256 | "%SystemRoot%\System32\findstr.exe" /i /c:"%sha%" >nul
exit /b %errorlevel%
:fail
echo Download or verification failed. Do not install. Check disk space and try again.
pause
exit /b 1
