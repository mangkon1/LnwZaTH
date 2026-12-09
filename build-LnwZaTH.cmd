@echo off
rem Builds engine\ and copies LnwZaTH.exe + replacement shaders into bin\.
rem Needs Rust (rustup), VS 2022 C++ Build Tools and a Windows SDK with dxc.exe.
setlocal
set "ROOT=%~dp0"
pushd "%ROOT%engine" || exit /b 1
cargo build --release -p larp
if errorlevel 1 ( popd & echo Build failed. & pause & exit /b 1 )
popd
if not exist "%ROOT%bin" mkdir "%ROOT%bin"
copy /y "%ROOT%engine\target\release\LnwZaTH.exe" "%ROOT%bin\LnwZaTH.exe" >nul
if exist "%ROOT%engine\target\shader-replace" robocopy "%ROOT%engine\target\shader-replace" "%ROOT%bin\shader-replace" /MIR /NJH /NJS /NFL /NDL >nul
echo.
echo Built: %ROOT%bin\LnwZaTH.exe
echo Put AMD FSR runtime DLLs (amd_fidelityfx_loader_dx12.dll, amd_fidelityfx_upscaler_dx12.dll,
echo amd_fidelityfx_framegeneration_dx12.dll) into %ROOT%bin\fsr\ for FSR 4 upscaling / frame generation.
pause
