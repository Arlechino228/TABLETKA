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
sudo pacman -Syu --needed base-devel git cmake ninja pkgconf openssl libarchive \
  qt6-base qt6-declarative qt6-shadertools qt6-tools qt6-wayland \
  kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem kservice kio \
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

### 5. Install for the current user (optional)

```bash
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build-local --parallel 4
cmake --install build-local --component Desktop
"$HOME/.local/bin/dynamic-island" --settings
```

Open TABLETKA from the KDE application menu or pin it to the task manager. The tray menu
also opens settings, restores visibility or interaction, and restarts or quits the app.
In **General**, enable **Start at login** if desired. To uninstall, disable **Start at login**,
quit TABLETKA, and remove the four installed files:

```bash
rm -- "$HOME/.local/bin/dynamic-island" \
  "$HOME/.local/bin/tabletka-update-helper" \
  "$HOME/.local/share/applications/dynamic-island.desktop" \
  "$HOME/.local/share/icons/hicolor/scalable/apps/tabletka.svg"
```

#### Smart Behavior

Change modes in the island's integrated settings. Changes apply immediately and are saved.

| Mode | Behavior |
| --- | --- |
| Always Visible | Keeps the island in its usual position at its configured size. |
| Smart Auto-Hide | Hides the island when it overlaps a maximized window. The hide and reveal delays are configurable. |
| Reserved Space | Reserves a strip at the top of the output on KDE Wayland. The default is 38 logical pixels, adjustable from 20 to 100. |
| Click-Through | Keeps the island visible and sends pointer input to the window underneath. Opacity is adjustable. Toggle interaction from the tray or a global shortcut. |
| Adaptive Position | Moves or shrinks the island to avoid the active window on its output. It can use mini mode or hide when there is no safe placement. This is the default until a mode is saved. |

**App Rules** can override the mode and preferred position for an application or
hide TABLETKA for that application. Fullscreen and screen-lock protections have
separate settings. Adaptive Position works from window frames reported by the
bundled KWin session script. Browsers are identified by their application IDs.
The script is loaded while TABLETKA runs and unloaded on exit.

The proposed shortcuts are **Meta+Alt+T** for visibility, **S** for settings,
**M** for mini mode, **I** for pointer interaction, and **R** for restoring
the preferred position. If a combination is occupied, TABLETKA tries adding
**Shift**. See the assigned shortcuts in Smart Behavior and edit them in
**System Settings → Shortcuts → TABLETKA**. You can also open settings from
the launcher or the tray.

#### TABLETKA Search

Open **TABLETKA Search** in the island from the dashboard, the KDE launcher’s
**Search** action, or **Meta+Alt+Space**. If the combination is occupied,
TABLETKA tries **Meta+Alt+Shift+Space**. See the assigned shortcut in
**Settings → Search** and change it in **KDE System Settings → Shortcuts → TABLETKA**.
Search temporarily gives the island keyboard and pointer focus and restores
the previous Smart Behavior when closed.

| Key | Action |
| --- | --- |
| Tab / Shift+Tab | Switch categories |
| ↑ / ↓ | Select a result |
| Enter | Open the result or copy a calculation |
| Ctrl+C | Copy a file path or calculation result |
| Esc | Close Search or cancel a power confirmation |

- **Apps** searches names, descriptions and keywords in KDE’s desktop-entry
  catalog, with fuzzy matching. Star apps to save favorites, drag to reorder
  them, and manage or clear optional recent launches in Search settings.
- **Files** searches file and folder names and extensions. Open a file,
  open its containing folder, or copy its path. Hidden files are excluded
  by default. Install the optional `baloo` package before building to enable
  index lookup. The bounded fallback searches the configured directories
  or Desktop, Documents and Downloads.
- **System** opens KDE settings and TABLETKA tools such as Timer, Notes,
  Hardware Control and Smart Behavior. Sleep, Restart and Shutdown require
  confirmation.
- **Calculator** accepts expressions such as `sqrt(144)`, `2^8` and
  `15% din 240`. In **All**, use `app:`, `file:`, `settings:` or `calc:`
  to limit the search to one provider.

#### TABLETKA Update Center

Open **Settings → Updates** to check for signed TABLETKA releases, choose a channel,
review changes and download an update. Installation requires confirmation.
The Linux installer applies to user-local CMake installs and leaves distribution
packages under their original package manager. Builds without a configured Ed25519
public key refuse release offers. The source-build version defaults to
`0.0.0-dev.0`. See the [Update Center guide](docs/application-updates.md)
for compatibility, packaging, signing and rollback. See
[Release automation](docs/release-automation.md) for the GitHub Actions
workflow and approval process.

#### Binary Desktop bundle

For a compatible binary bundle, extract the Desktop archive and run
`bash install.sh`. The user installer needs the native runtime libraries
and KDE/Wayland plugins, with no build tools. It installs the app, launcher,
icon and update helper in `~/.local`. Enable autostart in Settings if desired.
To uninstall a bundle-managed installation, run
`"$HOME/.local/bin/tabletka-desktop-uninstall" --uninstall`.
The [cross-platform inventory](docs/cross-platform.md) covers packaging,
Windows parity and the shared update protocol.

### 6. Install system-wide (optional)

```bash
sudo cmake --install build
```

Launch TABLETKA from the application menu or terminal:

```bash
dynamic-island
```

Do not run TABLETKA as root.

### 7. Update TABLETKA

```bash
git pull --ff-only
cmake --build build --parallel 4
```

For a per-user installation, rebuild and reinstall the `Desktop` component from `build-local`.
If installed system-wide, repeat `sudo cmake --install build`.

Hardware control availability depends on the laptop model and system permissions.

### Tests

```bash
dbus-run-session -- ctest --test-dir build --output-on-failure
```

Known test issue on the Manjaro / Qt 6.12 test environment:
`cpp_poweractions` discovers three mock power actions where the test expects
five. The same failure was reproduced on commit `226956a`, before TABLETKA
Search, and is still present in the Linux Update Center test run. The test stays enabled.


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
sudo pacman -Syu --needed base-devel git cmake ninja pkgconf openssl libarchive \
  qt6-base qt6-declarative qt6-shadertools qt6-tools qt6-wayland \
  kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem kservice kio \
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

### 5. Установка для текущего пользователя (необязательно)

```bash
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build-local --parallel 4
cmake --install build-local --component Desktop
"$HOME/.local/bin/dynamic-island" --settings
```

Запускайте TABLETKA через меню приложений KDE или закрепите её в диспетчере задач.
Из системного лотка можно открыть настройки, вернуть видимость или управление
мышью, перезапустить или закрыть приложение. Автозапуск включается в разделе
**General**. Для удаления отключите автозапуск, закройте TABLETKA и удалите четыре
файла, перечисленные в английской инструкции.

#### Smart Behavior

| Режим | Поведение |
| --- | --- |
| Always Visible | Остров остаётся на обычном месте с заданным размером. |
| Smart Auto-Hide | Скрывает остров при пересечении с развёрнутым окном. Задержки скрытия и показа настраиваются. |
| Reserved Space | Резервирует верхнюю полосу в KDE Wayland. По умолчанию 38 логических пикселей, диапазон от 20 до 100. |
| Click-Through | Остров виден, а события мыши получает окно под ним. Прозрачность настраивается. Вернуть управление можно из лотка или сочетанием клавиш. |
| Adaptive Position | Перемещает или уменьшает остров, чтобы освободить активное окно. Если безопасного места нет, остров может перейти в мини-режим или скрыться. Это режим по умолчанию до сохранения выбора. |

Настройки применяются сразу и сохраняются. **App Rules** задаёт отдельные режимы
и позиции для приложений. Защита при полноэкранном режиме и блокировке экрана
настраивается отдельно. Adaptive Position получает геометрию окон от KWin и
распознаёт браузеры по идентификаторам приложений. Сочетания клавиш можно
посмотреть в Smart Behavior и изменить в **Параметры системы → Комбинации клавиш → TABLETKA**.

#### TABLETKA Search

Поиск открывается из панели TABLETKA, действием **Search** в меню KDE или
сочетанием **Meta+Alt+Space**. При конфликте приложение пробует
**Meta+Alt+Shift+Space**. Фактическое сочетание видно в разделе **Settings → Search**.

Поиск объединяет приложения, файлы и каталоги, настройки, действия TABLETKA
и калькулятор. Поддерживаются избранное, история запусков и префиксы
`app:`, `file:`, `settings:`, `calc:`. **Tab** меняет категорию, **↑/↓**
выбирают результат, **Enter** открывает его, **Ctrl+C** копирует путь или
результат вычисления, **Esc** закрывает поиск. Для поиска по индексу KDE
установите необязательный пакет `baloo` перед сборкой.

### 6. Установка в систему (необязательно)

```bash
sudo cmake --install build
```

Запустите TABLETKA через меню приложений или терминал:

```bash
dynamic-island
```

Не запускайте TABLETKA от имени root.

### 7. Обновление приложения

```bash
git pull --ff-only
cmake --build build --parallel 4
```

При установке для текущего пользователя пересоберите и переустановите компонент `Desktop` из `build-local`.
При системной установке повторите команду `sudo cmake --install build`.

Доступность управления оборудованием зависит от модели ноутбука и системных разрешений.
