@echo off
rem Builds engine\ and copies LnwZaTH.exe + replacement shaders into bin\.
rem Needs Rust (rustup), VS 2022 C++ Build Tools and a Windows SDK with dxc.exe.
rem (Prebuilt alternative: the Windows x64 prerelease zip; it was cross-built with cargo-xwin and a static CRT.)
setlocal
set "ROOT=%~dp0"
pushd "%ROOT%engine" || exit /b 1
rem Release profile (engine\Cargo.toml): opt-level 3, fat LTO, codegen-units 1. Set here too,
rem so an inherited CARGO_PROFILE_RELEASE_* or RUSTFLAGS from the shell cannot change it.
set "RUSTFLAGS="
set "CARGO_ENCODED_RUSTFLAGS="
set "CARGO_PROFILE_RELEASE_OPT_LEVEL=3"
set "CARGO_PROFILE_RELEASE_LTO=fat"
set "CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1"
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
echo NVIDIA: put nvngx_dlss.dll (and nvngx_dlssg.dll for DLSS frame generation on RTX 40/50)
echo into %ROOT%bin\dlss\ for DLSS. Without them FSR is used.
pause
