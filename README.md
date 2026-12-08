<h1 align="center">TABLETKA</h1>

<p align="center">A native Dynamic Island for KDE Plasma and Windows, built with C++, Qt 6 and QML.</p>

<p align="center">
  <img alt="Windows 11 x64" src="https://img.shields.io/badge/Windows_11-x64-0078D4">
  <img alt="Linux" src="https://img.shields.io/badge/Linux-KDE_Plasma-1D99F3">
  <img alt="C++" src="https://img.shields.io/badge/C%2B%2B-17-00599C">
  <img alt="Qt 6" src="https://img.shields.io/badge/Qt-6-41CD52">
  <img alt="QML" src="https://img.shields.io/badge/QML-native_UI-41CD52">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/License-MIT-blue"></a>
  <a href="https://github.com/Arlechino228/TABLETKA/actions"><img alt="GitHub Actions" src="https://img.shields.io/badge/GitHub-Actions-2088FF"></a>
  <a href="https://github.com/Arlechino228/TABLETKA/releases"><img alt="GitHub Releases" src="https://img.shields.io/github/v/release/Arlechino228/TABLETKA?include_prereleases&amp;label=GitHub%20Releases"></a>
</p>

## Download TABLETKA

| Platform | Availability |
| --- | --- |
| [Linux releases](https://github.com/Arlechino228/TABLETKA/releases) | [Development release v1.2.0-dev.2](https://github.com/Arlechino228/TABLETKA/releases/tag/v1.2.0-dev.2) includes a signed Update Center package for existing Manjaro installations. The stand-alone Desktop installer is currently a CI artifact. |
| [Windows releases](https://github.com/Arlechino228/TABLETKA/releases) | **Development Preview.** Windows 11 x64 Setup and Portable packages have been built and tested in CI. A public Windows release is pending. |

The [cross-platform preparation run](https://github.com/Arlechino228/TABLETKA/actions/runs/48066445081) contains the Windows and Linux test artifacts. GitHub may require sign-in to download Actions artifacts.

[English](#english) · [Русский](#русский) · [Română](#română)

## English

### System requirements

| Platform | Requirements |
| --- | --- |
| Linux | Arch Linux or Manjaro x86_64 with KDE Plasma 6 on Wayland, an up-to-date system, Qt 6.8+ and a PipeWire or PulseAudio session. Use a package built for your distribution. |
| Windows | Windows 11 x64 is the validated preview target. Setup and Portable bundle Qt, KDE libraries and the MSVC runtime. |

### Installation

#### Windows Setup

When a Windows-compatible version appears in [GitHub Releases](https://github.com/Arlechino228/TABLETKA/releases), open its **Assets**, download and run `TABLETKA-Setup-x64.exe`, then open **TABLETKA** from the Start Menu. To remove an installed copy, use **Settings → Apps → Installed apps**.

#### Windows Portable

Choose a Windows-compatible version and download `TABLETKA-Portable-x64.zip` from its **Assets**. Extract the entire archive and launch `TABLETKA.exe` inside the extracted `TABLETKA` folder. Keep the executable and its supporting files together.

#### Linux Desktop

1. Choose the `TABLETKA-Linux-x86_64-Desktop-<version>.tar.gz` bundle built for your distribution. In the linked Actions run, download `linux-arch-1` or `linux-manjaro-1` and extract the outer artifact ZIP first. The public `TABLETKA-Linux-x86_64.tar.gz` is the in-app update payload.
2. Install the [Linux runtime dependencies](#linux-runtime-dependencies) and extract the Desktop archive.
3. Open a terminal in the extracted `TABLETKA-Desktop` directory and run `bash install.sh`. Open **TABLETKA** from the KDE application menu. You can also run `"$HOME/.local/bin/dynamic-island"`.
4. To remove a Desktop bundle installation, run `"$HOME/.local/bin/tabletka-desktop-uninstall" --uninstall`. Your preferences and app data are kept.

The installer runs as your desktop user. The tray menu provides Settings, visibility, restart and quit. Enable **Start at login** in Settings if desired.

#### Linux runtime dependencies

```bash
sudo pacman -Syu --needed openssl libarchive dbus libpulse polkit \
  qt6-base qt6-declarative qt6-wayland kcalendarcore kguiaddons kconfig kidletime \
  kglobalaccel kwindowsystem kservice kio baloo kitemmodels kirigami \
  layer-shell-qt plasma-workspace plasma-pa
```

These packages cover the CI Desktop bundles, including builds with Baloo support. Ordinary installation uses the packaged binaries.

### Features and compatibility

| Feature | Linux | Windows Development Preview |
| --- | --- | --- |
| Dynamic Island | Native Plasma overlay, tray and launcher | Native Win32 overlay, tray and launcher |
| Smart Behavior | Always Visible, Smart Auto-Hide, Reserved Space, Click-Through and Adaptive Position | All five modes implemented. Browser placement, mixed DPI and multi-monitor behavior still need wider validation. |
| Universal Search | Apps, files, settings, app actions and calculator | Apps, files, settings, app actions and calculator. Uses Windows Search with a bounded fallback. |
| App Launcher | KDE app catalog, favorites and recent launches | Start Menu and AppsFolder, favorites and recent launches |
| Hardware Control | Supported laptop controls depend on hardware, drivers and permissions | In development |
| Hardware Monitoring | CPU, GPU and fan readings where drivers expose them | Battery status available. Sensor monitoring is in development. |
| Media Controls | MPRIS playback and audio controls | Windows media sessions and Core Audio |
| Weather, Timer and Notes | Available | Available in the preview |
| Update Center | Signed updates for compatible local installations | Signed Inno and Portable update paths tested with test packages. Manual restore and forced-interruption recovery are in development. |

Open Search from the island or with **Meta+Alt+Space** on KDE or **Ctrl+Alt+Space** on Windows. Use **Tab** to change categories, **↑/↓** to select, **Enter** to open and **Esc** to close. Search supports `app:`, `file:`, `settings:` and `calc:`. On KDE, see **System Settings → Shortcuts → TABLETKA** for the assigned shortcuts. App Rules can override Smart Behavior for individual applications.

### Automatic updates

1. Open **Settings → Updates** and select a channel such as **Stable**, **Beta** or **Development**.
2. Select **Check now**, then **Download** when a compatible update is offered.
3. Select **Install update** and confirm. TABLETKA authenticates the manifest with **Ed25519** and checks the package against the signed **SHA-256** hash before installation.

The current public release is on the Development channel. Windows update delivery requires a published Windows package. On Linux, packages managed by the distribution and system-wide builds keep their original update method. See the [Update Center guide](docs/application-updates.md).

### Known limitations

- The Linux Desktop bundle must match the distribution and system libraries. The current public in-app update targets Manjaro. Arch Desktop builds are available for testing in CI.
- Windows preview packages still need installation and uninstall testing on a clean Windows 11 image. Hardware sensors and controls depend on platform support.
- Adaptive Position uses window geometry available from the system. Where that information is limited, placement is conservative.

## Русский

TABLETKA — нативный Dynamic Island для KDE Plasma и Windows. В компактной панели доступны запуск приложений, поиск, управление медиа, погода, таймер, заметки и обновления.

### Системные требования

Для Linux нужны актуальные Arch Linux или Manjaro x86_64 с KDE Plasma 6 и Wayland, Qt 6.8+ и PipeWire или PulseAudio. Целевая система предварительной версии Windows — Windows 11 x64. Библиотеки для Windows включены в пакеты.

### Установка

- **Windows Setup.** Windows пока имеет статус **Development Preview**. Когда появится совместимая версия в [GitHub Releases](https://github.com/Arlechino228/TABLETKA/releases), скачайте `TABLETKA-Setup-x64.exe` из **Assets**, запустите установщик и откройте TABLETKA из меню «Пуск». Удаление выполняется через **Параметры → Приложения → Установленные приложения**.
- **Windows Portable.** Скачайте `TABLETKA-Portable-x64.zip` из **Assets** совместимой версии, распакуйте архив целиком и запустите `TABLETKA.exe` из папки `TABLETKA`.
- **Linux Desktop.** Выберите `TABLETKA-Linux-x86_64-Desktop-<version>.tar.gz` для своего дистрибутива. Сейчас эти пакеты доступны в [сборке CI](https://github.com/Arlechino228/TABLETKA/actions/runs/48066445081), в артефактах `linux-arch-1` и `linux-manjaro-1`. Распакуйте внешний ZIP, установите [зависимости](#linux-runtime-dependencies), распакуйте архив Desktop и выполните `bash install.sh` из папки `TABLETKA-Desktop`. Запустите TABLETKA через меню KDE. Для удаления выполните `"$HOME/.local/bin/tabletka-desktop-uninstall" --uninstall`.

### Возможности и ограничения

На Linux и в предварительной версии Windows доступны Dynamic Island, пять режимов Smart Behavior, Universal Search, запуск приложений, управление медиа, погода, таймер и заметки. В Linux управление оборудованием и показания датчиков зависят от драйверов и разрешений. На Windows доступны сведения о батарее, а управление оборудованием и мониторинг датчиков ещё разрабатываются. Режимы работы с несколькими мониторами и разным DPI на Windows требуют дополнительной проверки. См. [таблицу совместимости](#features-and-compatibility).

### Автоматические обновления

Откройте **Settings → Updates**, выберите канал и нажмите **Check now**. Для совместимого обновления нажмите **Download**, затем **Install update** и подтвердите действие. Подпись манифеста проверяется с помощью **Ed25519**, а целостность пакета — по **SHA-256**. В публичной версии обновление доступно для совместимых установок Manjaro. Публичный пакет обновления Windows ещё готовится.

[Сборка из исходного кода](#build-from-source) · [Участие в проекте и сообщения об ошибках](#contributing) · [Лицензия MIT](LICENSE)

## Română

TABLETKA este o insulă dinamică nativă pentru KDE Plasma și Windows. Panoul compact oferă lansare de aplicații, căutare, comenzi media, vreme, temporizator, notițe și actualizări.

### Cerințe de sistem

Pe Linux, folosește Arch Linux sau Manjaro x86_64 actualizat, cu KDE Plasma 6 pe Wayland, Qt 6.8+ și PipeWire sau PulseAudio. Versiunea preliminară Windows este validată pe Windows 11 x64 și include bibliotecile necesare.

### Instalare

- **Windows Setup.** Windows este în stadiul **Development Preview**. Când apare o versiune compatibilă în [GitHub Releases](https://github.com/Arlechino228/TABLETKA/releases), descarcă `TABLETKA-Setup-x64.exe` din **Assets**, pornește instalatorul și lansează TABLETKA din meniul Start. Dezinstalarea se face din **Settings → Apps → Installed apps**.
- **Windows Portable.** Descarcă `TABLETKA-Portable-x64.zip` din **Assets** ale unei versiuni compatibile. Extrage complet arhiva și pornește `TABLETKA.exe` din directorul `TABLETKA` extras.
- **Linux Desktop.** Alege arhiva `TABLETKA-Linux-x86_64-Desktop-<version>.tar.gz` pentru distribuția ta. Pachetele sunt disponibile momentan în [rularea CI](https://github.com/Arlechino228/TABLETKA/actions/runs/48066445081), ca artefacte `linux-arch-1` și `linux-manjaro-1`. Extrage ZIP-ul exterior, instalează [dependențele runtime](#linux-runtime-dependencies), extrage arhiva Desktop și rulează `bash install.sh` din directorul `TABLETKA-Desktop`. Pornește aplicația din meniul KDE. Pentru dezinstalare, rulează `"$HOME/.local/bin/tabletka-desktop-uninstall" --uninstall`.

### Funcții și limitări

Linux și versiunea preliminară Windows includ Dynamic Island, cele cinci moduri Smart Behavior, Universal Search, App Launcher, comenzi media, vreme, temporizator și notițe. Pe Linux, controlul hardware și citirea senzorilor depind de drivere și permisiuni. Pe Windows este disponibilă starea bateriei, iar controlul hardware și monitorizarea senzorilor sunt în dezvoltare. Comportamentul pe mai multe monitoare și la scalări DPI diferite mai trebuie verificat pe Windows. Consultă [tabelul de compatibilitate](#features-and-compatibility).

### Actualizări automate

Deschide **Settings → Updates**, selectează canalul și apasă **Check now**. Dacă există o versiune compatibilă, apasă **Download**, apoi **Install update** și confirmă. TABLETKA verifică semnătura manifestului cu **Ed25519** și integritatea pachetului cu **SHA-256**. Actualizarea publică disponibilă acum vizează instalările Manjaro compatibile. Pachetele de actualizare Windows încă nu sunt publicate.

[Compilare din surse](#build-from-source) · [Contribuții și raportarea problemelor](#contributing) · [Licență MIT](LICENSE)

## Build from source

The Linux build requires CMake 3.24+, a C++17 compiler and the runtime dependencies above. The Windows build uses the Windows source branch and the packaging instructions linked below.

### Linux source build

```bash
sudo pacman -Syu --needed base-devel git cmake ninja pkgconf openssl libarchive \
  qt6-base qt6-declarative qt6-shadertools qt6-tools qt6-wayland \
  kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem kservice kio \
  kirigami layer-shell-qt plasma-workspace plasma-pa dbus libpulse polkit

git clone https://github.com/Arlechino228/TABLETKA.git
cd TABLETKA
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel 4
./build/dynamic-island
```

Install `baloo` before configuring if you want KDE index lookup. For an optional per-user installation from source, build and install the Desktop component:

```bash
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build-local --parallel 4
cmake --install build-local --component Desktop
"$HOME/.local/bin/dynamic-island" --settings
```

To remove this CMake-installed copy, disable **Start at login**, quit TABLETKA, and remove the four Desktop component files:

```bash
rm -- "$HOME/.local/bin/dynamic-island" \
  "$HOME/.local/bin/tabletka-update-helper" \
  "$HOME/.local/share/applications/dynamic-island.desktop" \
  "$HOME/.local/share/icons/hicolor/scalable/apps/tabletka.svg"
```

For an optional system-wide installation, use `sudo cmake --install build`, then launch `dynamic-island` as your desktop user. To update a source build, run `git pull --ff-only` and `cmake --build build --parallel 4`. For an installed copy, rebuild and repeat the corresponding install step.

Run the Linux tests:

```bash
dbus-run-session -- ctest --test-dir build --output-on-failure
```

The [cross-platform preparation run](https://github.com/Arlechino228/TABLETKA/actions/runs/48066445081) passed all 18 CTest tests on each of Arch and Manjaro, and all 16 on Windows.

### Windows source build

Use the [Windows build and packaging guide](https://github.com/Arlechino228/TABLETKA/blob/develop-windows/docs/windows-port.md) for the Visual Studio x64 shell, Qt and KDE Craft prefix, Inno Setup and CTest. The [release automation guide](docs/release-automation.md) covers the common CI workflow.

## Contributing

Read the [contribution guide](CONTRIBUTING.md) and [cross-platform architecture notes](docs/cross-platform.md) before proposing a change.

### Report a bug

Open a [GitHub issue](https://github.com/Arlechino228/TABLETKA/issues/new). Include your TABLETKA version, Windows version or Linux distribution and desktop session, installation type, and steps to reproduce the issue.

## License

TABLETKA is distributed under the [MIT License](LICENSE).
