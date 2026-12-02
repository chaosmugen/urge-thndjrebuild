@echo off
setlocal EnableExtensions

rem ---------------------------------------------------------------------------
rem URGE Windows build without AVX2.
rem Usage:
rem   build_noavx2.bat        - prompt for build mode
rem   build_noavx2.bat 1      - incremental build
rem   build_noavx2.bat 2      - clean full rebuild
rem Output: out\winout-noavx2\Game.exe
rem Log:    build_windows_noavx2.log
rem ---------------------------------------------------------------------------

set "MODE="
set "ARG=%~1"
if defined ARG set "ARG=%ARG:-=%"
if defined ARG set "ARG=%ARG:/=%"
if /i "%ARG%"=="1" set "MODE=1"
if /i "%ARG%"=="2" set "MODE=2"
if /i "%ARG%"=="incremental" set "MODE=1"
if /i "%ARG%"=="full" set "MODE=2"
if /i "%ARG%"=="clean" set "MODE=2"

if not defined MODE (
    echo ============================================================
    echo  URGE Windows Build - NO AVX2
    echo ------------------------------------------------------------
    echo   [1] Incremental build - reuse out\winout-noavx2
    echo   [2] Full rebuild      - wipe out\winout-noavx2
    echo ============================================================
    goto :ask_mode
)
goto :mode_ready

:ask_mode
set "CHOICE="
set /p "CHOICE=Select build mode [1/2] (Enter = 1): "
if defined CHOICE set "CHOICE=%CHOICE: =%"
if not defined CHOICE set "MODE=1"
if "%CHOICE%"=="1" set "MODE=1"
if "%CHOICE%"=="2" set "MODE=2"
if defined MODE goto :mode_ready
echo [WARN] Invalid input. Please enter 1 or 2.
goto :ask_mode

:mode_ready
set "SCRIPT_DIR=%~dp0"
set "PROJECT_DIR=%SCRIPT_DIR%"
set "BUILD_DIR=%PROJECT_DIR%out\winout-noavx2"
set "LOG=%PROJECT_DIR%build_windows_noavx2.log"

echo [MODE] Build mode = %MODE% (1=incremental, 2=full)
echo [%date% %time%] Starting URGE Windows build (mode=%MODE%, no AVX2)... > "%LOG%"

rem ---------------------------------------------------------------------------
rem Resolve and initialize the MSVC x64 toolchain automatically.
rem ---------------------------------------------------------------------------
set "PF=%ProgramFiles%"
set "PF86=%ProgramFiles(x86)%"
set "VSWHERE=%PF86%\Microsoft Visual Studio\Installer\vswhere.exe"
set "VS_PATH="
if exist "%VSWHERE%" (
    for /f "tokens=*" %%I in ('"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath') do set "VS_PATH=%%I"
)
if not defined VS_PATH (
    for %%D in (
        "%PF%\Microsoft Visual Studio\2022\Enterprise"
        "%PF%\Microsoft Visual Studio\2022\Professional"
        "%PF%\Microsoft Visual Studio\2022\Community"
        "%PF%\Microsoft Visual Studio\2022\BuildTools"
        "%PF86%\Microsoft Visual Studio\2019\Enterprise"
        "%PF86%\Microsoft Visual Studio\2019\Professional"
        "%PF86%\Microsoft Visual Studio\2019\Community"
        "%PF86%\Microsoft Visual Studio\2019\BuildTools"
    ) do if not defined VS_PATH if exist "%%~D\VC\Auxiliary\Build\vcvarsall.bat" set "VS_PATH=%%~D"
)

if not defined VS_PATH (
    set "ERR_MSG=Visual Studio with C++ tools not found. Install VS 2022 with Desktop development with C++."
    goto :fail
)

set "VCVARS=%VS_PATH%\VC\Auxiliary\Build\vcvarsall.bat"
if not exist "%VCVARS%" (
    set "ERR_MSG=vcvarsall.bat not found: %VCVARS%"
    goto :fail
)

echo [TOOL] Visual Studio : %VS_PATH%
if exist "%PF86%\Microsoft Visual Studio\Installer\vswhere.exe" set "PATH=%PF86%\Microsoft Visual Studio\Installer;%PATH%"
echo [TOOL] vcvarsall x64
call "%VCVARS%" x64 >nul
where cl >nul 2>&1
if errorlevel 1 (
    set "ERR_MSG=cl.exe still not on PATH after vcvarsall x64."
    goto :fail
)

where cmake >nul 2>&1
if errorlevel 1 if exist "%VS_PATH%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin" set "PATH=%VS_PATH%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin;%PATH%"
where ninja >nul 2>&1
if errorlevel 1 if exist "%VS_PATH%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja" set "PATH=%VS_PATH%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja;%PATH%"
where cmake >nul 2>&1
if errorlevel 1 (
    set "ERR_MSG=cmake not found on PATH (and none bundled with Visual Studio)."
    goto :fail
)
where ninja >nul 2>&1
if errorlevel 1 (
    set "ERR_MSG=ninja not found on PATH (and none bundled with Visual Studio)."
    goto :fail
)

set "RUBY_ROOT=%PROJECT_DIR%ruby40"
set "PATH=%RUBY_ROOT%\bin;%PATH%"

if not exist "%VULKAN_SDK%\Include\vulkan\vulkan.h" (
    set "VULKAN_SDK="
    for /f "delims=" %%D in ('dir /b /ad /o-n "C:\VulkanSDK" 2^>nul') do if not defined VULKAN_SDK if exist "C:\VulkanSDK\%%D\Include\vulkan\vulkan.h" set "VULKAN_SDK=C:\VulkanSDK\%%D"
)
if defined VULKAN_SDK (
    echo [TOOL] Vulkan SDK  : %VULKAN_SDK%
) else (
    echo [WARN] Vulkan SDK not found; the Vulkan backend may fail to configure.
)

set "RUBYOPT=-EUTF-8"

set "Ruby_EXECUTABLE=%RUBY_ROOT%\bin\ruby.exe"
set "Ruby_LIBRARY=%RUBY_ROOT%\lib\libx64-ucrt-ruby400.dll.a"
set "Ruby_INCLUDE_DIR=%RUBY_ROOT%\include"
set "Ruby_CONFIG_INCLUDE_DIR=%RUBY_ROOT%\include"

if not exist "%Ruby_EXECUTABLE%" (
    set "ERR_MSG=Bundled ruby not found at %Ruby_EXECUTABLE%"
    goto :fail
)

cd /d "%PROJECT_DIR%"

echo [MODE] Build directory: %BUILD_DIR%
if "%MODE%"=="2" (
  echo [MODE] Full rebuild: removing "%BUILD_DIR%"
  if exist "%BUILD_DIR%" rmdir /s /q "%BUILD_DIR%" 2>nul
) else (
  echo [MODE] Incremental build
)
if not exist "%BUILD_DIR%" mkdir "%BUILD_DIR%" 2>nul

echo [STEP] cmake configure MSVC cl + Ninja, no AVX2
cmake -S . -B "%BUILD_DIR%" -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_C_COMPILER=cl ^
  -DCMAKE_CXX_COMPILER=cl ^
  -DRuby_EXECUTABLE="%Ruby_EXECUTABLE%" ^
  -DRuby_LIBRARY="%Ruby_LIBRARY%" ^
  -DRuby_INCLUDE_DIR="%Ruby_INCLUDE_DIR%" ^
  -DRuby_CONFIG_INCLUDE_DIR="%Ruby_CONFIG_INCLUDE_DIR%" ^
  -DDILIGENT_MSVC_RELEASE_COMPILE_OPTIONS:STRING=/GL ^
  -DCMAKE_C_COMPILER_LAUNCHER= -DCMAKE_CXX_COMPILER_LAUNCHER= ^
  >> "%LOG%" 2>&1
if errorlevel 1 (
    set "ERR_MSG=cmake configure failed. See %LOG%"
    goto :fail
)

echo [STEP] cmake build target Game
cmake --build "%BUILD_DIR%" --target Game >> "%LOG%" 2>&1
set "BUILD_RC=%errorlevel%"

echo EXIT_CODE=%BUILD_RC% >> "%LOG%"

if %BUILD_RC%==0 (
    echo [DONE] Build succeeded. Game: %BUILD_DIR%\Game.exe
) else (
    echo [FAIL] Build failed code %BUILD_RC%. See %LOG%
)

call :pause
endlocal & exit /b %BUILD_RC%

:pause
if "%URGE_NO_PAUSE%"=="1" exit /b 0
echo.
echo Press any key to close this window...
pause >nul
exit /b 0

:fail
echo.
echo [ERROR] %ERR_MSG%
call :pause
endlocal & exit /b 1
