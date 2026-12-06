# TABLETKA

# TABLETKA

A native desktop companion for Linux and KDE Plasma.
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
  kirigami layer-shell-qt plasma-workspace plasma-pa dbus libpulse polkit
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

The native Windows backend targets Windows 10 x64 (version 1809 or later) and Windows 11 x64. These are build targets. A native MSVC build and hardware verification are still pending. [Qt 6.8 platform requirements](https://doc.qt.io/qt-6.8/windows.html) · [Windows media session requirements](https://learn.microsoft.com/en-us/uwp/api/windows.media.control.globalsystemmediatransportcontrolssessionmanager)

#### Build and run with MSVC

1. Install Visual Studio 2022 with **Desktop development with C++**, the x64 MSVC tools, a Windows SDK with C++/WinRT headers (10.0.22621.0 or later), and CMake 3.24 or later. [C++/WinRT setup](https://learn.microsoft.com/en-us/windows/apps/develop/cpp-winrt/get-started)
2. Use a single MSVC x64 dependency prefix with Qt 6.8 or newer, Qt Declarative and Shader Tools, KF6 Kirigami, KCalendarCore and KIconThemes, plus Breeze icons. KDE Craft is one way to provision those dependencies. In its x64 MSVC shell, run `craft kirigami kcalendarcore kiconthemes breeze-icons`. Install any missing Qt modules from the same Craft prefix. [KDE Craft setup](https://develop.kde.org/docs/getting-started/building/craft/craft-windows/) · [Kirigami icons on Windows](https://develop.kde.org/docs/getting-started/kirigami/platforms-windows/#shipping-icons)
3. In the Craft shell (or an x64 Developer PowerShell configured for your dependency prefix), run from the root of your local `develop-windows` checkout. Adjust the prefix if Craft is installed elsewhere.

```powershell
$prefix = 'C:\CraftRoot'
$env:PATH = "$prefix/bin;$env:PATH"
cmake -S . -B ../tabletka-build-windows-x64 -G "Visual Studio 17 2022" -A x64 "-DCMAKE_PREFIX_PATH=$prefix"
cmake --build ../tabletka-build-windows-x64 --config Release --parallel
ctest --test-dir ../tabletka-build-windows-x64 -C Release --output-on-failure
Start-Process ../tabletka-build-windows-x64/Release/dynamic-island.exe
```

This procedure runs from a development environment with Qt and KF6 available. If Qt reports a missing QML module, set `QML_IMPORT_PATH` to the Qt/KF6 QML installation root, which contains `org\kde\kirigami`. A standalone distribution also needs the Qt platform and QML plugins, KDE plugin DLLs and icon theme assets, and the MSVC runtime. [Qt deployment documentation](https://doc.qt.io/qt-6.8/windows-deployment.html)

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
  kirigami layer-shell-qt plasma-workspace plasma-pa dbus libpulse polkit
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
