cmake_minimum_required(VERSION 3.24)
project(dynamic-island LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Unversioned development builds use a sentinel, never a release tag.
set(TABLETKA_VERSION "0.0.0-dev.0" CACHE STRING "TABLETKA build SemVer")
set(TABLETKA_UPDATE_PUBLIC_KEY "" CACHE STRING "Raw Ed25519 public key (64 hex characters)")
file(STRINGS /etc/os-release TABLETKA_OS_ID_LINE REGEX "^ID=" LIMIT_COUNT 1)
string(REGEX REPLACE "^ID=\"?([A-Za-z0-9_-]+)\"?$" "\\1" TABLETKA_UPDATE_DISTRO "${TABLETKA_OS_ID_LINE}")
if(NOT TABLETKA_UPDATE_DISTRO MATCHES "^[A-Za-z0-9_-]+$")
    set(TABLETKA_UPDATE_DISTRO "unknown")
endif()
set(TABLETKA_UPDATE_ABI "${TABLETKA_UPDATE_DISTRO}-plasma6-v1" CACHE STRING "Linux update compatibility identifier")
if(NOT TABLETKA_VERSION MATCHES "^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)(-(beta|dev)\\.(0|[1-9][0-9]*))?$")
    message(FATAL_ERROR "TABLETKA_VERSION must be MAJOR.MINOR.PATCH with an optional -beta.N or -dev.N")
endif()
string(LENGTH "${TABLETKA_UPDATE_PUBLIC_KEY}" TABLETKA_UPDATE_KEY_LENGTH)
if(NOT TABLETKA_UPDATE_PUBLIC_KEY STREQUAL "" AND
   (NOT TABLETKA_UPDATE_KEY_LENGTH EQUAL 64 OR NOT TABLETKA_UPDATE_PUBLIC_KEY MATCHES "^[0-9A-Fa-f]+$"))
    message(FATAL_ERROR "Invalid Ed25519 public key")
endif()
if(NOT TABLETKA_UPDATE_ABI MATCHES "^[A-Za-z0-9_-]+$")
    message(FATAL_ERROR "Invalid update ABI identifier")
endif()
configure_file(src/updater/updateproduct.h.in updateproduct.h @ONLY)
find_package(OpenSSL REQUIRED COMPONENTS Crypto)
find_package(LibArchive REQUIRED)

find_package(Qt6 6.8 REQUIRED COMPONENTS Gui Quick QuickTest DBus Network Widgets ShaderTools Concurrent)
find_package(KF6CalendarCore REQUIRED)
find_package(KF6GuiAddons REQUIRED)
find_package(KF6Config REQUIRED)
find_package(KF6IdleTime REQUIRED)
find_package(KF6GlobalAccel REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6KIO REQUIRED)
find_package(KF6Baloo QUIET)
find_package(PkgConfig REQUIRED)
pkg_check_modules(DBUS1 REQUIRED IMPORTED_TARGET dbus-1)
pkg_check_modules(PULSE REQUIRED IMPORTED_TARGET libpulse)
find_package(LayerShellQt REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)

include(GNUInstallDirs)
include(cmake/TabletkaSourceLayout.cmake)
add_library(tabletka_cpupolicy STATIC src/hardware/cpupolicy.cpp src/hardware/cpupolicy.h)
target_link_libraries(tabletka_cpupolicy PUBLIC Qt6::Core)
target_include_directories(tabletka_cpupolicy PUBLIC src/hardware)
add_executable(tabletka-cpu-policy src/hardware/cpupolicyhelper.cpp)
target_link_libraries(tabletka-cpu-policy PRIVATE tabletka_cpupolicy)
set_target_properties(tabletka-cpu-policy PROPERTIES SKIP_BUILD_RPATH TRUE INSTALL_RPATH "")
set(TABLETKA_CPU_HELPER_DIR "/usr/lib/tabletka" CACHE PATH "System-only directory for the CPU policy helper")
set(TABLETKA_POLKIT_ACTION_DIR "/usr/share/polkit-1/actions" CACHE PATH "System Polkit action directory")
configure_file(data/org.tabletka.cpupolicy.policy.in org.tabletka.cpupolicy.policy @ONLY)
install(TARGETS tabletka-cpu-policy RUNTIME DESTINATION ${TABLETKA_CPU_HELPER_DIR} COMPONENT CpuPolicy)
install(FILES ${CMAKE_BINARY_DIR}/org.tabletka.cpupolicy.policy DESTINATION ${TABLETKA_POLKIT_ACTION_DIR} COMPONENT CpuPolicy)

add_library(tabletka_search STATIC src/platform/linux/searchbackend.cpp src/platform/linux/searchbackend.h)
target_include_directories(tabletka_search PUBLIC src/platform/linux)
target_link_libraries(tabletka_search PUBLIC Qt6::Gui Qt6::Concurrent KF6::ConfigCore KF6::Service KF6::KIOGui)
if(TARGET KF6::Baloo)
    target_link_libraries(tabletka_search PRIVATE KF6::Baloo)
    target_compile_definitions(tabletka_search PRIVATE TABLETKA_HAVE_BALOO)
endif()

add_library(tabletka_update_core STATIC src/updater/updateverification.cpp src/updater/updateverification.h)
target_include_directories(tabletka_update_core PUBLIC src/updater ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(tabletka_update_core PUBLIC Qt6::Core PRIVATE OpenSSL::Crypto)
# Shared Qt Network client. The executable supplies the platform-specific UpdateTarget.
add_library(tabletka_update_client STATIC src/updater/appupdater.cpp src/updater/appupdater.h)
target_link_libraries(tabletka_update_client PUBLIC tabletka_update_core Qt6::Network)

add_library(tabletka_update_linux STATIC src/updater/linuxupdate.cpp src/updater/linuxupdate.h)
target_link_libraries(tabletka_update_linux PUBLIC tabletka_update_core PRIVATE LibArchive::LibArchive)
add_executable(tabletka-update-helper src/updater/updatehelper.cpp)
target_link_libraries(tabletka-update-helper PRIVATE tabletka_update_linux)
install(TARGETS tabletka-update-helper RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR} COMPONENT Desktop)

qt_add_executable(dynamic-island src/core/main.cpp src/platform/linux/linuxdesktop.cpp src/platform/linux/linuxdesktop.h src/updater/linuxupdatetarget.cpp)
qt_add_qml_module(dynamic-island
    URI Island
    RESOURCES
        qml/settings/icons/back.svg qml/settings/icons/cursor.svg qml/settings/icons/gauge.svg qml/settings/icons/general.svg qml/settings/icons/grid.svg qml/settings/icons/layers.svg qml/settings/icons/palette.svg qml/settings/icons/search.svg qml/settings/icons/updates.svg
        qml/weather-icons/cloud.svg qml/weather-icons/cold.svg qml/weather-icons/fog.svg qml/weather-icons/partly.svg qml/weather-icons/rain.svg qml/weather-icons/snow.svg qml/weather-icons/sun.svg qml/weather-icons/unknown.svg qml/weather-icons/wind.svg
        qml/fan.svg qml/charging.svg qml/raindrop.svg qml/snowflake.svg
    SOURCES
        src/platform/linux/islandgifs.h src/platform/linux/islandgifs.cpp
        src/platform/linux/shelltray.cpp src/platform/linux/shelltray.h
        src/platform/linux/audiospectrum.h src/platform/linux/audiospectrum.cpp
        src/platform/linux/wifinetworks.h src/platform/linux/wifinetworks.cpp
        src/hardware/hardwarecontrol.h src/hardware/hardwarecontrol.cpp
        src/hardware/hardwaretelemetry.h src/hardware/hardwaretelemetry.cpp
        src/platform/linux/poweractions.h src/platform/linux/poweractions.cpp
        src/platform/linux/inputregion.h src/platform/linux/inputregion.cpp
        src/platform/linux/notifier.h src/platform/linux/notifier.cpp
        src/platform/linux/systemstatus.h src/platform/linux/systemstatus.cpp
        src/core/appconfig.h src/core/appconfig.cpp
        src/services/calendarsource.h src/services/calendarsource.cpp
        src/services/clipboardhistory.h src/services/clipboardhistory.cpp
        src/services/notesstore.h src/services/notesstore.cpp
        src/core/covercolor.h src/core/covercolor.cpp
        src/platform/linux/blursettings.h src/platform/linux/blursettings.cpp
        src/platform/linux/windowactivator.h src/platform/linux/windowactivator.cpp
        src/platform/linux/notificationwatcher.h src/platform/linux/notificationwatcher.cpp
        src/services/notificationlog.h src/services/notificationlog.cpp
        src/platform/linux/bluetoothwatcher.h src/platform/linux/bluetoothwatcher.cpp
        src/platform/linux/plasmasettings.h src/platform/linux/plasmasettings.cpp
        src/platform/linux/camerawatcher.h src/platform/linux/camerawatcher.cpp
        src/platform/linux/capslockwatcher.h src/platform/linux/capslockwatcher.cpp
        src/platform/linux/updateswatcher.h src/platform/linux/updateswatcher.cpp
        src/platform/linux/jobwatcher.h src/platform/linux/jobwatcher.cpp
        src/platform/linux/fullscreenwatcher.h src/platform/linux/fullscreenwatcher.cpp
        src/platform/linux/panelshortcut.h src/platform/linux/panelshortcut.cpp
        src/platform/linux/mpriseeks.h src/platform/linux/mpriseeks.cpp
    QML_FILES
        qml/settings/SettingsHeader.qml
        qml/settings/SettingsPage.qml
        qml/settings/SettingsSidebar.qml
        qml/settings/SettingsTheme.qml
        qml/settings/SettingsWindow.qml
        qml/settings/components/ColourField.qml
        qml/settings/components/MiniPill.qml
        qml/settings/components/Presets.qml
        qml/settings/components/SettingCheck.qml
        qml/settings/components/SettingsCard.qml
        qml/settings/components/SettingsComboBox.qml
        qml/settings/components/SettingsButton.qml
        qml/settings/components/SettingsToggle.qml
        qml/settings/components/SettingsExpandable.qml
        qml/settings/components/SettingsIcon.qml
        qml/settings/components/SliderRow.qml
        qml/settings/pages/AppearancePage.qml
        qml/settings/pages/CalendarPage.qml
        qml/settings/pages/CharacterPage.qml
        qml/settings/pages/EffectsPage.qml
        qml/settings/pages/GeneralPage.qml
        qml/settings/pages/IdlePage.qml
        qml/settings/pages/InteractionPage.qml
        qml/settings/pages/LayoutPage.qml
        qml/settings/pages/MusicPage.qml
        qml/settings/pages/NotificationsPage.qml
        qml/settings/pages/PerformancePage.qml
        qml/settings/pages/SearchPage.qml
        qml/settings/pages/SmartPage.qml
        qml/settings/pages/TimerPage.qml
        qml/settings/pages/UpdatesPage.qml
        qml/settings/pages/WeatherSettingsPage.qml
        qml/settings/settingsIndex.js
        qml/IslandGif.qml
        qml/IslandGifSettings.qml
        qml/IslandOutline.qml
        qml/IslandStyleSettings.qml
        qml/IslandSurface.qml
        qml/IslandTheme.qml
        qml/islandtheme.js
        qml/WeatherGlyph.qml qml/island/PerformanceManager.qml qml/settings/PerformanceSettings.qml qml/layouts/ShellLayout.qml qml/layouts/ShellGroup.qml qml/settings/ShellSettings.qml qml/UpdateCenter.qml qml/SearchPanel.qml qml/SearchSettings.qml qml/SmartBehavior.qml qml/SmartBehaviorSettings.qml qml/smartbehavior.js qml/PillButton.qml qml/HoldAction.qml qml/PillSlider.qml qml/SegmentedPills.qml qml/SystemPanel.qml qml/WifiPanel.qml qml/IslandCharacter.qml qml/characters.js qml/CharacterWeather.qml qml/AudioSpectrumEdge.qml qml/PillWeather.qml qml/WeatherPage.qml qml/HardwareSlider.qml qml/FanCurveGraph.qml qml/HardwarePanel.qml qml/PowerPanel.qml qml/Main.qml qml/logic.js qml/PlayerSource.qml qml/MprisPlayers.qml qml/Bars.qml qml/Island.qml qml/ControlButton.qml qml/CoverArt.qml qml/MusicPlayer.qml qml/HomePanel.qml qml/TimerModel.qml qml/TimerCard.qml qml/QuickButtons.qml qml/weather.js qml/WeatherSource.qml qml/WeatherCard.qml qml/MonthCalendar.qml qml/UpNext.qml qml/MusicCard.qml qml/Prefs.qml qml/Tape.qml qml/TimerTab.qml qml/Pill.qml qml/PixelCat.qml qml/CharacterEyes.qml qml/IdleArt.qml qml/VolumeSlider.qml qml/Mixer.qml qml/SoundSource.qml qml/ClipboardTab.qml qml/NotesTab.qml qml/AlertView.qml qml/ShelfTab.qml qml/ColorTab.qml qml/JobsModel.qml qml/NotificationHistory.qml qml/NotificationsTab.qml qml/LyricsSource.qml qml/LyricsView.qml qml/UpdatesTab.qml qml/Slide.qml qml/TourCard.qml qml/PillMenu.qml qml/PeekSeekBar.qml qml/LivePosition.qml qml/CoverFlyer.qml qml/BluetoothDevices.qml
)
target_include_directories(dynamic-island PRIVATE src)
qt_add_resources(dynamic-island "kwin" PREFIX "/" FILES data/kwin/fullscreen.js data/tabletka.svg)
qt_add_shaders(dynamic-island "shaders" PREFIX "/" FILES shaders/aurora.frag shaders/wave.frag shaders/fireflies.frag)
target_compile_definitions(dynamic-island PRIVATE TABLETKA_CPU_HELPER="${TABLETKA_CPU_HELPER_DIR}/tabletka-cpu-policy")
target_link_libraries(dynamic-island PRIVATE tabletka_source_layout tabletka_update_client tabletka_update_linux tabletka_search tabletka_cpupolicy Qt6::Widgets Qt6::Quick Qt6::DBus Qt6::Network Qt6::Concurrent KF6::CalendarCore KF6::GuiAddons KF6::ConfigCore KF6::IdleTime KF6::GlobalAccel KF6::WindowSystem PkgConfig::DBUS1 PkgConfig::PULSE LayerShellQt::Interface)

install(TARGETS dynamic-island RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR} COMPONENT Desktop)

enable_testing()
find_program(QMLTESTRUNNER qmltestrunner HINTS ${QT6_INSTALL_PREFIX}/${QT6_INSTALL_BINS} /usr/lib/qt6/bin REQUIRED)
add_test(NAME qml COMMAND ${QMLTESTRUNNER} -input ${CMAKE_SOURCE_DIR}/tests -import ${CMAKE_BINARY_DIR})
# Hidden window: the tests simulate the mouse, and a visible one pops up on screen and catches the real pointer.
set_tests_properties(qml PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

configure_file(data/dynamic-island.desktop.in dynamic-island.desktop @ONLY)
install(FILES ${CMAKE_BINARY_DIR}/dynamic-island.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications COMPONENT Desktop)
install(FILES data/tabletka.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps COMPONENT Desktop)

find_package(Qt6 REQUIRED COMPONENTS Test)
qt_add_executable(tst_updateverification tests/unit/cpp/tst_updateverification.cpp)
target_link_libraries(tst_updateverification PRIVATE tabletka_source_layout)
target_link_libraries(tst_updateverification PRIVATE tabletka_update_linux Qt6::Test)
add_test(NAME cpp_updateverification COMMAND tst_updateverification)
qt_add_executable(tst_appupdater tests/unit/cpp/tst_appupdater.cpp src/updater/linuxupdatetarget.cpp)
target_link_libraries(tst_appupdater PRIVATE tabletka_source_layout)
target_link_libraries(tst_appupdater PRIVATE tabletka_update_client tabletka_update_linux OpenSSL::Crypto Qt6::Test)
add_test(NAME cpp_appupdater COMMAND tst_appupdater)


qt_add_executable(tst_searchbackend tests/unit/cpp/tst_searchbackend.cpp)
target_link_libraries(tst_searchbackend PRIVATE tabletka_source_layout)
target_link_libraries(tst_searchbackend PRIVATE tabletka_search Qt6::Test Qt6::Widgets)
add_test(NAME cpp_searchbackend COMMAND dbus-run-session -- $<TARGET_FILE:tst_searchbackend>)
set_tests_properties(cpp_searchbackend PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# A private session bus, so the fake players never meet the real ones.
qt_add_executable(tst_mpriseeks tests/unit/cpp/tst_mpriseeks.cpp src/platform/linux/mpriseeks.cpp src/platform/linux/mpriseeks.h)
target_link_libraries(tst_mpriseeks PRIVATE tabletka_source_layout)
target_include_directories(tst_mpriseeks PRIVATE src)
target_link_libraries(tst_mpriseeks PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_mpriseeks COMMAND dbus-run-session -- $<TARGET_FILE:tst_mpriseeks>)
qt_add_executable(tst_systemstatus tests/unit/cpp/tst_systemstatus.cpp src/platform/linux/systemstatus.cpp src/platform/linux/systemstatus.h src/platform/linux/wifinetworks.cpp src/platform/linux/wifinetworks.h)
target_link_libraries(tst_systemstatus PRIVATE tabletka_source_layout)
target_include_directories(tst_systemstatus PRIVATE src)
target_link_libraries(tst_systemstatus PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::IdleTime)
add_test(NAME cpp_systemstatus COMMAND tst_systemstatus)

qt_add_executable(tst_calendar tests/unit/cpp/tst_calendar.cpp src/services/calendarsource.cpp src/services/calendarsource.h)
target_link_libraries(tst_calendar PRIVATE tabletka_source_layout)
target_include_directories(tst_calendar PRIVATE src)
target_link_libraries(tst_calendar PRIVATE Qt6::Test Qt6::Network Qt6::Qml Qt6::Concurrent KF6::CalendarCore)
add_test(NAME cpp_calendar COMMAND tst_calendar)

qt_add_executable(tst_appconfig tests/unit/cpp/tst_appconfig.cpp src/core/appconfig.cpp src/core/appconfig.h)
target_link_libraries(tst_appconfig PRIVATE tabletka_source_layout)
target_include_directories(tst_appconfig PRIVATE src)
target_link_libraries(tst_appconfig PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_appconfig COMMAND tst_appconfig)

qt_add_executable(tst_clipboard tests/unit/cpp/tst_clipboard.cpp src/services/clipboardhistory.cpp src/services/clipboardhistory.h)
target_link_libraries(tst_clipboard PRIVATE tabletka_source_layout)
target_include_directories(tst_clipboard PRIVATE src)
target_link_libraries(tst_clipboard PRIVATE Qt6::Test Qt6::Gui Qt6::Qml KF6::GuiAddons)
add_test(NAME cpp_clipboard COMMAND tst_clipboard)

qt_add_executable(tst_notes tests/unit/cpp/tst_notes.cpp src/services/notesstore.cpp src/services/notesstore.h)
target_link_libraries(tst_notes PRIVATE tabletka_source_layout)
target_include_directories(tst_notes PRIVATE src)
target_link_libraries(tst_notes PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_notes COMMAND tst_notes)


qt_add_executable(tst_covercolor tests/unit/cpp/tst_covercolor.cpp src/core/covercolor.cpp src/core/covercolor.h)
target_link_libraries(tst_covercolor PRIVATE tabletka_source_layout)
target_include_directories(tst_covercolor PRIVATE src)
target_link_libraries(tst_covercolor PRIVATE Qt6::Test Qt6::Gui Qt6::Network Qt6::Qml)
add_test(NAME cpp_covercolor COMMAND tst_covercolor)

qt_add_executable(tst_blursettings tests/unit/cpp/tst_blursettings.cpp src/platform/linux/blursettings.cpp src/platform/linux/blursettings.h)
target_link_libraries(tst_blursettings PRIVATE tabletka_source_layout)
target_include_directories(tst_blursettings PRIVATE src)
target_link_libraries(tst_blursettings PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::ConfigCore)
add_test(NAME cpp_blursettings COMMAND tst_blursettings)

qt_add_executable(tst_windowactivator tests/unit/cpp/tst_windowactivator.cpp src/platform/linux/windowactivator.cpp src/platform/linux/windowactivator.h)
target_link_libraries(tst_windowactivator PRIVATE tabletka_source_layout)
target_include_directories(tst_windowactivator PRIVATE src)
target_link_libraries(tst_windowactivator PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_windowactivator COMMAND tst_windowactivator)

qt_add_executable(tst_history tests/unit/cpp/tst_history.cpp src/services/notificationlog.cpp src/services/notificationlog.h)
target_link_libraries(tst_history PRIVATE tabletka_source_layout)
target_include_directories(tst_history PRIVATE src)
target_link_libraries(tst_history PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_history COMMAND tst_history)

qt_add_executable(tst_watchers tests/unit/cpp/tst_watchers.cpp src/platform/linux/notificationwatcher.cpp src/platform/linux/notificationwatcher.h src/platform/linux/jobwatcher.cpp src/platform/linux/jobwatcher.h src/platform/linux/bluetoothwatcher.cpp src/platform/linux/bluetoothwatcher.h
    src/platform/linux/plasmasettings.cpp src/platform/linux/plasmasettings.h src/platform/linux/camerawatcher.cpp src/platform/linux/camerawatcher.h src/platform/linux/capslockwatcher.cpp src/platform/linux/capslockwatcher.h src/platform/linux/updateswatcher.cpp src/platform/linux/updateswatcher.h src/platform/linux/fullscreenwatcher.cpp src/platform/linux/fullscreenwatcher.h src/platform/linux/inputregion.cpp src/platform/linux/inputregion.h)
target_link_libraries(tst_watchers PRIVATE tabletka_source_layout)
target_include_directories(tst_watchers PRIVATE src)
target_link_libraries(tst_watchers PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::ConfigCore KF6::WindowSystem PkgConfig::DBUS1 LayerShellQt::Interface)
add_test(NAME cpp_watchers COMMAND tst_watchers)
set_tests_properties(cpp_watchers PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

qt_add_executable(tst_poweractions tests/unit/cpp/tst_poweractions.cpp src/platform/linux/poweractions.cpp src/platform/linux/poweractions.h)
target_link_libraries(tst_poweractions PRIVATE tabletka_source_layout)
target_include_directories(tst_poweractions PRIVATE src)
target_link_libraries(tst_poweractions PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_poweractions COMMAND dbus-run-session -- ${CMAKE_COMMAND} -E env TABLETKA_PRIVATE_POWER_TEST=1 $<TARGET_FILE:tst_poweractions>)

qt_add_executable(tst_hardwarecontrol tests/unit/cpp/tst_hardwarecontrol.cpp src/hardware/hardwarecontrol.cpp src/hardware/hardwarecontrol.h
    src/hardware/hardwaretelemetry.cpp src/hardware/hardwaretelemetry.h)
target_link_libraries(tst_hardwarecontrol PRIVATE tabletka_source_layout)
target_include_directories(tst_hardwarecontrol PRIVATE src)
target_link_libraries(tst_hardwarecontrol PRIVATE tabletka_cpupolicy Qt6::Test Qt6::DBus Qt6::Qml Qt6::Concurrent)
add_test(NAME cpp_hardwarecontrol COMMAND tst_hardwarecontrol)

qt_add_executable(tst_audiospectrum tests/unit/cpp/tst_audiospectrum.cpp src/platform/linux/audiospectrum.cpp src/platform/linux/audiospectrum.h)
target_link_libraries(tst_audiospectrum PRIVATE tabletka_source_layout)
target_include_directories(tst_audiospectrum PRIVATE src)
target_link_libraries(tst_audiospectrum PRIVATE Qt6::Test Qt6::Qml PkgConfig::PULSE)
add_test(NAME cpp_audiospectrum COMMAND tst_audiospectrum)


qt_add_executable(tst_islandgifs tests/unit/cpp/tst_islandgifs.cpp
    src/platform/linux/islandgifs.cpp src/platform/linux/islandgifs.h)
target_link_libraries(tst_islandgifs PRIVATE tabletka_source_layout Qt6::Test Qt6::Gui Qt6::Qml Qt6::Concurrent)
add_test(NAME cpp_islandgifs COMMAND tst_islandgifs)
