@echo off
setlocal
pushd "%~dp0" || exit /b 1
if /I "%VSCMD_ARG_TGT_ARCH%"=="x64" goto :compile
for /f "usebackq tokens=*" %%i in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VCROOT=%%i"
if not defined VCROOT goto :fail
call "%VCROOT%\VC\Auxiliary\Build\vcvars64.bat" >nul || goto :fail
:compile
if not exist target mkdir target
set "FLAGS=/nologo /O2 /MD /std:c++17 /EHsc /utf-8 /W4 /WX /DWIN32_LEAN_AND_MEAN"
set "LIBS=kernel32.lib ntdll.lib userenv.lib ws2_32.lib dbghelp.lib bcrypt.lib advapi32.lib user32.lib"
cargo build --manifest-path matcher\Cargo.toml --release --locked --offline || goto :fail
cl %FLAGS% /LD plugin.cpp /Fotarget\plugin.obj matcher\target\release\vicki_matcher.lib %LIBS% /link /out:target\VickiVoice.asi /implib:target\VickiVoice.lib || goto :fail
if /i not "%~1"=="test" goto :done
cargo test --manifest-path matcher\Cargo.toml --release --offline --locked || goto :fail
if defined VICKI_TEST_BANK cargo test --manifest-path matcher\Cargo.toml --release --offline --locked original_bank -- --ignored --nocapture || goto :fail
cargo build --manifest-path matcher\Cargo.toml --target-dir target\fixture --release --locked --offline --features test-fixture || goto :fail
cl %FLAGS% check.cpp /Fotarget\check.obj /Fetarget\check.exe target\fixture\release\vicki_matcher.lib %LIBS% || goto :fail
target\check.exe "%~2" "%~3" "%~4" "%~5" || goto :fail
:done
popd
exit /b 0
:fail
popd
exit /b 1
