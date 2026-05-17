@echo off
title LibreTranslate - WoWTranslate Backend
color 0A

echo ============================================
echo   LibreTranslate - WoWTranslate Backend
echo ============================================
echo.
echo   Translation: Chinese ^<-^> English
echo   URL: http://127.0.0.1:5000
echo.
echo   Keep this window open while playing WoW.
echo   Close it when you are done playing.
echo.
echo ============================================
echo.

REM -------------------------------------------------------
REM STEP 1: Check Python is available
REM -------------------------------------------------------
where python >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo ERROR: Python not found in PATH.
    echo.
    echo Please install Python 3.8+ from https://www.python.org/downloads/
    echo Make sure to check "Add Python to PATH" during installation.
    echo.
    pause
    exit /b 1
)

REM -------------------------------------------------------
REM STEP 2: Install libretranslate if not present
REM -------------------------------------------------------
where libretranslate >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [Setup] libretranslate not found. Installing now...
    echo This may take a few minutes on first run.
    echo.
    python -m pip install libretranslate
    if %ERRORLEVEL% neq 0 (
        echo ERROR: Failed to install libretranslate.
        echo Try running: python -m pip install libretranslate
        pause
        exit /b 1
    )
    echo.
    echo [Setup] libretranslate installed successfully.
    echo.
) else (
    echo [OK] libretranslate is installed.
)

REM -------------------------------------------------------
REM STEP 3: Pre-download zh and en language models if needed
REM         This uses argostranslate directly so we don't
REM         hit the LibreTranslate first-run crash when
REM         models aren't downloaded yet.
REM -------------------------------------------------------
echo [Setup] Checking language models (zh ^<-^> en)...
python -c ^
    "import argostranslate.package, argostranslate.translate; " ^
    "installed = {(p.from_code, p.to_code) for p in argostranslate.translate.get_installed_languages() if hasattr(p,'from_code')}; " ^
    "needed = [('zh','en'),('en','zh')]; " ^
    "missing = [p for p in needed if p not in installed]; " ^
    "exit(0) if not missing else exit(1)" >nul 2>&1

if %ERRORLEVEL% neq 0 (
    echo [Setup] Downloading zh ^<-^> en language models...
    echo         This is a one-time download of ~150 MB. Please wait.
    echo.
    python -c "import argostranslate.package; argostranslate.package.update_package_index(); available = argostranslate.package.get_available_packages(); pkgs = [p for p in available if (p.from_code=='zh' and p.to_code=='en') or (p.from_code=='en' and p.to_code=='zh')]; [p.install() for p in pkgs]; print('[Setup] Language models installed.')"
    if %ERRORLEVEL% neq 0 (
        echo ERROR: Failed to download language models. Check your internet connection.
        pause
        exit /b 1
    )
) else (
    echo [OK] Language models are ready.
)

echo.
echo ============================================
echo   Starting LibreTranslate server...
echo   Open WoW now. Keep this window open.
echo ============================================
echo.

libretranslate --load-only en,zh --host 127.0.0.1 --port 5000

echo.
echo LibreTranslate has stopped.
pause
