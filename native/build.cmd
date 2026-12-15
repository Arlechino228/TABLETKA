@echo off
setlocal
cd /d "%~dp0"
if not defined QTDIR set "QTDIR=%CD%\build\qt"
set "PATH=%QTDIR%\bin;%PATH%"
if not defined VSCMD_VER call "%ProgramFiles(x86)%\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
cmake -S . -B build/living -G Ninja -DCMAKE_BUILD_TYPE=Release "-DCMAKE_PREFIX_PATH=%QTDIR%" || exit /b 1
cmake --build build/living || exit /b 1
if /I "%QTDIR%"=="%CD%\build\qt" (
  for %%F in (b2-1.dll brotlicommon.dll brotlidec.dll bz2.dll freetype.dll harfbuzz.dll icudt78.dll icuin78.dll icuuc78.dll jpeg62.dll libcrypto-3-x64.dll libpng16.dll pcre2-16.dll Qt6Concurrent.dll Qt6Core.dll Qt6Gui.dll Qt6Network.dll Qt6OpenGL.dll Qt6Qml.dll Qt6QmlCore.dll Qt6QmlMeta.dll Qt6QmlModels.dll Qt6QmlWorkerScript.dll Qt6Quick.dll Qt6QuickShapes.dll Qt6QuickControls2Impl.dll Qt6QuickDialogs2.dll Qt6QuickDialogs2QuickImpl.dll Qt6QuickDialogs2Utils.dll Qt6QuickTemplates2.dll Qt6Svg.dll Qt6Widgets.dll zlib1.dll zstd.dll) do copy /Y "%QTDIR%\bin\%%F" "build\living\" >nul || exit /b 1
  >build\living\qt.conf echo [Paths]
  >>build\living\qt.conf echo Prefix=../qt
  >>build\living\qt.conf echo Plugins=../living/plugins
  for %%D in (iconengines imageformats networkinformation platforms styles tls) do (
    if not exist "build\living\plugins\%%D" mkdir "build\living\plugins\%%D"
  )
  for %%D in (iconengines imageformats networkinformation platforms styles) do copy /Y "%QTDIR%\plugins\%%D\*.dll" "build\living\plugins\%%D\" >nul || exit /b 1
  copy /Y "%QTDIR%\plugins\tls\qschannelbackend.dll" "build\living\plugins\tls\" >nul || exit /b 1
)
ctest --test-dir build/living --output-on-failure
