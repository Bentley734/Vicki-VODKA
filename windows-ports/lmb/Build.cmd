@echo off
rem SPDX-License-Identifier: GPL-3.0-or-later
setlocal
pushd "%~dp0" || exit /b 1
for /f "usebackq tokens=*" %%i in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VCROOT=%%i"
if not defined VCROOT (
    echo Install Visual Studio Build Tools with Desktop development with C++.
    goto fail
)
call "%VCROOT%\VC\Auxiliary\Build\vcvars64.bat" >nul || goto fail
if not exist build mkdir build

rem Pin the upstream MinHook v1.3.4 sources. Subsequent builds reuse the checkout.
set "MH=build\minhook"
set "PIN=c3fcafdc10146beb5919319d0683e44e3c30d537"
if not exist "%MH%\.git" (
    git clone --depth 1 --branch v1.3.4 --no-checkout https://github.com/TsudaKageyu/minhook.git "%MH%" || goto fail
    git -C "%MH%" checkout --detach %PIN% || goto fail
)
set "REV="
for /f %%i in ('git -C "%MH%" rev-parse HEAD') do set "REV=%%i"
if not "%REV%"=="%PIN%" goto unexpected
git -C "%MH%" diff --quiet HEAD -- include src LICENSE.txt || goto unexpected

set "RUST=--release --locked --manifest-path dialogue\Cargo.toml --target-dir build\rust --target x86_64-pc-windows-msvc"
cargo build %RUST% || goto fail
cargo test %RUST% || goto fail
if defined LMB_TEST_BIN (
    cargo test %RUST% both_081_cores -- --ignored || goto fail
)
if defined VICKI_TEST_BANK (
    cargo test %RUST% original_bank -- --ignored --nocapture || goto fail
)

cl /nologo /c /MD /O2 /Fobuild\ /I%MH%\include %MH%\src\buffer.c %MH%\src\hook.c %MH%\src\trampoline.c %MH%\src\hde\hde64.c || goto fail
set "LIBS=build\rust\x86_64-pc-windows-msvc\release\vicki_dialogue.lib build\buffer.obj build\hook.obj build\trampoline.obj build\hde64.obj bcrypt.lib advapi32.lib ws2_32.lib userenv.lib ntdll.lib kernel32.lib user32.lib"
set "FLAGS=/nologo /std:c++17 /MD /O2 /EHsc /W4 /utf-8 /Isdk /I%MH%\include"
cl %FLAGS% /LD plugin.cpp /Fobuild\plugin.obj /link /OUT:build\Vicki-LMB.asi /IMPLIB:build\Vicki-LMB.lib /OPT:REF /OPT:ICF %LIBS% || goto fail
cl %FLAGS% check.cpp /Fobuild\check.obj /Febuild\check.exe /link /OPT:REF %LIBS% || goto fail
if defined LMB_TEST_BIN (
    build\check.exe "%CD%\build\Vicki-LMB.asi" "%LMB_TEST_BIN%\larp.exe" "%LMB_TEST_BIN%\larp-znver5.exe" || goto fail
) else (
    build\check.exe "%CD%\build\Vicki-LMB.asi" || goto fail
)
echo Built and tested build\Vicki-LMB.asi
popd
exit /b 0

:unexpected
echo Unexpected or modified MinHook checkout. Move build\minhook aside and rebuild.
:fail
popd
exit /b 1
