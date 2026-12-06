# TABLETKA

A native desktop companion for Linux with KDE Plasma and for Windows.
Built with C++, Qt 6 and QML.

[English](#english) | [Русский](#русский)

---

## English

### Requirements

- Linux with KDE Plasma 6
- Qt 6.8+
- CMake 3.24+
- PipeWire or PulseAudio
- C++17 compiler

Arch Linux and Manjaro KDE are recommended.

### 1. Install dependencies

```bash
sudo pacman -Syu --needed base-devel git cmake ninja pkgconf \
  qt6-base qt6-declarative qt6-shadertools qt6-tools qt6-wayland \
  kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem \
  kirigami layer-shell-qt plasma-workspace plasma-pa dbus libpulse polkit openssl libarchive
```

### 2. Clone the repository

```bash
git clone https://github.com/Arlechino228/TABLETKA.git
cd TABLETKA
```

### 3. Build the application

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel 4
```

### 4. Launch TABLETKA

```bash
./build/dynamic-island
```

### 5. Install system-wide (optional)

```bash
sudo cmake --install build
```

Launch TABLETKA from the application menu or terminal:

```bash
dynamic-island
```

Do not run TABLETKA as root.

### 6. Update TABLETKA

```bash
git pull --ff-only
cmake --build build --parallel 4
```

If installed system-wide, repeat `sudo cmake --install build`.

Hardware control availability depends on the laptop model and system permissions.

### Windows 10 and 11 development build

#### Install or run without installation

For Windows 10 x64 (1809 or later) and Windows 11 x64, use the Windows x64 build artifacts. Both packages contain the application and its runtime dependencies.

- Run `TABLETKA-Setup-x64.exe`, choose English or Russian, and select the desktop shortcut and sign-in startup options you want. Launch **TABLETKA** from the Start menu. Remove it under **Settings → Apps**. The uninstaller removes the installed files, shortcuts and the startup entry pointing to this installation. It also offers to delete the settings, notes and history shared with portable copies.
- To run without installing, extract all of `TABLETKA-Portable-x64.zip` to a folder and open `TABLETKA.exe` inside it. Keep the executable and its neighboring files together. Settings and saved content use your Windows user profile.

Git, Node.js, Python, CMake, Qt and Visual Studio are needed only as applicable to development. End users can run either package without installing those tools.

The native Windows backend targets Windows 10 x64 (version 1809 or later) and Windows 11 x64. The MSVC Release build has run on Windows 11. Hardware-dependent features and Windows 10 compatibility still need verification on representative devices. [Qt 6.8 platform requirements](https://doc.qt.io/qt-6.8/windows.html) · [Windows media session requirements](https://learn.microsoft.com/en-us/uwp/api/windows.media.control.globalsystemmediatransportcontrolssessionmanager)

#### Build and run with MSVC

1. Install Visual Studio 2022 with **Desktop development with C++**, the x64 MSVC tools, a Windows SDK with C++/WinRT headers (10.0.22621.0 or later), and CMake 3.24 or later. [C++/WinRT setup](https://learn.microsoft.com/en-us/windows/apps/develop/cpp-winrt/get-started)
2. Use a single KDE Craft MSVC x64 prefix with Qt 6.8 or newer. Run the following commands in the Craft shell. [KDE Craft setup](https://develop.kde.org/docs/getting-started/building/craft/craft-windows/) · [Kirigami icons on Windows](https://develop.kde.org/docs/getting-started/kirigami/platforms-windows/#shipping-icons)

   ```powershell
   craft libs/qt6/qtbase libs/qt6/qtdeclarative libs/qt6/qtshadertools libs/qt6/qttools
   craft kde/frameworks/tier1/kirigami kde/frameworks/tier1/kcalendarcore kde/frameworks/tier3/kiconthemes kde/frameworks/tier1/breeze-icons
   ```
3. In the Craft shell (or an x64 Developer PowerShell configured for your dependency prefix), run from the root of your local `develop-windows` checkout. Adjust the prefix if Craft is installed elsewhere.

```powershell
$prefix = (Resolve-Path ./build/craft).Path
$env:PATH = "$prefix/bin;$env:PATH"
cmake -S . -B build/developer-windows-x64 -G "Visual Studio 17 2022" -A x64 "-DCMAKE_PREFIX_PATH=$prefix"
cmake --build build/developer-windows-x64 --config Release --parallel
ctest --test-dir build/developer-windows-x64 -C Release --output-on-failure
Start-Process build/developer-windows-x64/Release/dynamic-island.exe
```

This procedure runs from a development environment with Qt and KF6 available. If Qt reports a missing QML module, set `QML_IMPORT_PATH` to the Qt/KF6 QML installation root, which contains `org\kde\kirigami`. A standalone distribution also needs the Qt platform and QML plugins, KDE plugin DLLs and icon theme assets, and the MSVC runtime. [Qt deployment documentation](https://doc.qt.io/qt-6.8/windows-deployment.html)

To build both packages, open an x64 Visual Studio developer shell with Ninja and Inno Setup 6.7 available. From the repository root, run the following command with paths to your Craft installation and Inno Setup compiler.

```powershell
./packaging/windows/build.ps1 -CraftRoot ./build/craft -InnoCompiler ./build/inno/ISCC.exe
```

The script builds Release, runs CTest, checks startup from the staged distribution, and writes both packages to `dist/windows`. The **Windows x64 packages** workflow uploads the two files as workflow artifacts.

### Application updates

Open **Settings → Updates** for the current version, release notes, download progress, and update preferences. Stable follows normal releases, Beta includes beta and release candidates, and Development includes development prereleases. Switching channels does not downgrade an installed version. Automatic checking starts shortly after launch and repeats every six hours. Automatic download and installation are opt-in. Installation restarts TABLETKA.

Windows Inno Setup installs keep their existing shortcuts and sign-in startup choice. Windows and Linux portable packages update in their original folder through a temporary helper. The helper keeps a copy of the previous application files until the new version renders and acknowledges startup. If installation or startup fails, it attempts to restore the previous files and restart them. User profile settings, notes and preferences stay in their existing locations. Keep the application in a dedicated writable folder. On Linux, distro packages and system-wide builds must be updated by their original installation method. The provided Linux x86_64 portable archive requires compatible system libraries such as those on the Arch Linux build runner.

### Signing an update release

GitHub Releases uses a detached Ed25519 signature over the JSON manifest. The manifest contains the release version, notes, and SHA-256 digest and byte size of each package. Configure `TABLETKA_UPDATE_PUBLIC_KEY` as a repository variable containing the 32-byte raw Ed25519 public key in hexadecimal. The Windows build script accepts `-UpdatePublicKey`, and CMake accepts `-DTABLETKA_UPDATE_PUBLIC_KEY=...`. Builds without a key reject release metadata and packages.

Keep the PEM private key in the protected GitHub environment `tabletka-release` as `TABLETKA_UPDATE_PRIVATE_KEY_PEM`. Configure required reviewers on that environment before enabling publication. The **Prepare TABLETKA update release** workflow runs manually on `develop-windows` and builds both platform artifacts. Publishing additionally requires the publish option, an existing `v<version>` tag on the selected commit, and the protected signing key. The public key compiled into the builds must match the signing key.

#### Native checks on a Windows computer

- Switch between pill and notch, expand and collapse the panel, and click a window immediately behind the transparent areas and the rounded corners. Check text focus in Settings and Notes, Alt+Tab, and tray hide, show and quit.
- Use the tray's **Monitor** menu to move the island between displays at different DPI settings. Change the primary display, disconnect the selected monitor and verify placement on the remaining display. Try the taskbar at the top and bottom.
- Toggle **Start at login**, sign out and back in, then disable it and repeat. Repeat if the executable is moved. Verify clipboard text and images with a separate application and check that items marked for exclusion from clipboard history are skipped.
- On a battery-powered device, connect and disconnect power and compare the readings with Windows. Try the available power plans and verify the active plan in Windows.
- Start a player that appears in Windows media controls. Check the title, artist, artwork, play/pause, next and previous. Open the mixer, change the output, input and application levels, and compare them with Settings. Check that the spectrum reacts to audio and releases on silence or when hidden. Switch the default audio device while playing.
- Compare CPU, GPU and memory in Task Manager with the island idle, the mixer open, and the spectrum running. Repeat on Windows 10 and Windows 11. Record the OS build, DPI, audio device and media app for any discrepancy.

#### Windows scope and limits

- The Windows shell uses a transparent Qt window, a native shaped region, tray commands and per-user sign-in startup. Monitor selection follows the primary display by default and is scoped to the current session.
- Battery percentage, AC connection, discharging estimate and the standard installed Windows power plans are supported by the backend. Battery health, wattage, charge-time estimates and Windows 11 power-mode overlays are outside this implementation. The lock action is available from the power panel.
- The Core Audio mixer controls the current default input and output and the output's audio sessions. Use Windows Settings to change the default device. Session discovery runs only while the mixer is visible. Level meters and WASAPI loopback capture run on demand. DRM-protected audio and unsupported endpoint formats can yield no spectrum. [WASAPI loopback](https://learn.microsoft.com/en-us/windows/win32/coreaudio/loopback-recording)
- Media controls and artwork depend on the session's published capabilities and metadata. Application audio levels are available in the mixer. The media-session API supplies no per-player volume slider.
- Windows system notification history, global shortcuts, fullscreen detection, background job tracking, system blur, Wi-Fi and Bluetooth controls, Windows Update integration and OEM hardware controls retain their QML components and await native adapters.

---

## Русский

### Установка и запуск в Windows

Пакеты предназначены для Windows 10 x64 (версия 1809 или новее) и Windows 11 x64. Они содержат приложение и библиотеки, необходимые для запуска. Устанавливать Git, Node.js, Python, CMake, Qt или Visual Studio пользователю не нужно.

- Запустите `TABLETKA-Setup-x64.exe`, выберите русский или английский язык и отметьте нужные параметры ярлыка на рабочем столе и запуска при входе в Windows. Чтобы открыть приложение, выберите **TABLETKA** в меню «Пуск». Для удаления используйте **Параметры → Приложения**. Будут удалены установленные файлы, ярлыки и запись автозапуска этой установки. При желании можно также удалить настройки, заметки и историю, общие с портативными копиями.
- Для запуска без установки полностью распакуйте `TABLETKA-Portable-x64.zip` в отдельную папку и откройте `TABLETKA.exe`. Храните программу и библиотеки в одной папке. Настройки и личные данные сохраняются в профиле пользователя Windows.

Разработчики могут собрать оба пакета скриптом `packaging/windows/build.ps1` из x64 Developer PowerShell, указав каталог KDE Craft и путь к `ISCC.exe`. Готовые файлы появятся в `dist/windows`.

### Обновления приложения

Откройте **Settings → Updates**, чтобы проверить версию, посмотреть список изменений и выбрать канал Stable, Beta или Development. Автоматическая загрузка и установка включаются отдельно. Установка перезапускает TABLETKA. Если новая версия не запускается, программа обновления пытается восстановить предыдущие файлы. Настройки и заметки остаются в профиле пользователя.

Для сборки без доверенного ключа установка обновлений недоступна. В Linux системные пакеты обновляются через исходный менеджер пакетов. Встроенная установка предназначена для портативной сборки в отдельном доступном для записи каталоге.

### Системные требования

- Linux с KDE Plasma 6
- Qt 6.8+
- CMake 3.24+
- PipeWire или PulseAudio
- Компилятор C++17

Рекомендуется Arch Linux или Manjaro KDE.

### 1. Установка зависимостей

```bash
sudo pacman -Syu --needed base-devel git cmake ninja pkgconf \
  qt6-base qt6-declarative qt6-shadertools qt6-tools qt6-wayland \
  kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem \
  kirigami layer-shell-qt plasma-workspace plasma-pa dbus libpulse polkit openssl libarchive
```

### 2. Скачивание проекта

```bash
git clone https://github.com/Arlechino228/TABLETKA.git
cd TABLETKA
```

### 3. Сборка приложения

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel 4
```

### 4. Запуск TABLETKA

```bash
./build/dynamic-island
```

### 5. Установка в систему (необязательно)

```bash
sudo cmake --install build
```

Запустите TABLETKA через меню приложений или терминал:

```bash
dynamic-island
```

Не запускайте TABLETKA от имени root.

### 6. Обновление приложения

```bash
git pull --ff-only
cmake --build build --parallel 4
```

При системной установке повторите команду `sudo cmake --install build`.

Доступность управления оборудованием зависит от модели ноутбука и системных разрешений.
