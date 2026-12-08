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
configure_file(src/update/updateproduct.h.in updateproduct.h @ONLY)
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
add_library(tabletka_cpupolicy STATIC src/cpupolicy.cpp src/cpupolicy.h)
target_link_libraries(tabletka_cpupolicy PUBLIC Qt6::Core)
target_include_directories(tabletka_cpupolicy PUBLIC src)
add_executable(tabletka-cpu-policy src/cpupolicyhelper.cpp)
target_link_libraries(tabletka-cpu-policy PRIVATE tabletka_cpupolicy)
set_target_properties(tabletka-cpu-policy PROPERTIES SKIP_BUILD_RPATH TRUE INSTALL_RPATH "")
set(TABLETKA_CPU_HELPER_DIR "/usr/lib/tabletka" CACHE PATH "System-only directory for the CPU policy helper")
set(TABLETKA_POLKIT_ACTION_DIR "/usr/share/polkit-1/actions" CACHE PATH "System Polkit action directory")
configure_file(data/org.tabletka.cpupolicy.policy.in org.tabletka.cpupolicy.policy @ONLY)
install(TARGETS tabletka-cpu-policy RUNTIME DESTINATION ${TABLETKA_CPU_HELPER_DIR} COMPONENT CpuPolicy)
install(FILES ${CMAKE_BINARY_DIR}/org.tabletka.cpupolicy.policy DESTINATION ${TABLETKA_POLKIT_ACTION_DIR} COMPONENT CpuPolicy)

add_library(tabletka_search STATIC src/searchbackend.cpp src/searchbackend.h)
target_include_directories(tabletka_search PUBLIC src)
target_link_libraries(tabletka_search PUBLIC Qt6::Gui Qt6::Concurrent KF6::ConfigCore KF6::Service KF6::KIOGui)
if(TARGET KF6::Baloo)
    target_link_libraries(tabletka_search PRIVATE KF6::Baloo)
    target_compile_definitions(tabletka_search PRIVATE TABLETKA_HAVE_BALOO)
endif()

add_library(tabletka_update_core STATIC src/update/updateverification.cpp src/update/updateverification.h)
target_include_directories(tabletka_update_core PUBLIC src/update ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(tabletka_update_core PUBLIC Qt6::Core PRIVATE OpenSSL::Crypto)
# Shared Qt Network client. The executable supplies the platform-specific UpdateTarget.
add_library(tabletka_update_client STATIC src/update/appupdater.cpp src/update/appupdater.h)
target_link_libraries(tabletka_update_client PUBLIC tabletka_update_core Qt6::Network)

add_library(tabletka_update_linux STATIC src/update/linuxupdate.cpp src/update/linuxupdate.h)
target_link_libraries(tabletka_update_linux PUBLIC tabletka_update_core PRIVATE LibArchive::LibArchive)
add_executable(tabletka-update-helper src/update/updatehelper.cpp)
target_link_libraries(tabletka-update-helper PRIVATE tabletka_update_linux)
install(TARGETS tabletka-update-helper RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR} COMPONENT Desktop)

qt_add_executable(dynamic-island src/main.cpp src/linuxdesktop.cpp src/linuxdesktop.h src/update/linuxupdatetarget.cpp)
qt_add_qml_module(dynamic-island
    URI Island
    RESOURCES qml/fan.svg qml/charging.svg qml/raindrop.svg qml/snowflake.svg
    SOURCES src/audiospectrum.h src/audiospectrum.cpp src/wifinetworks.h src/wifinetworks.cpp src/hardwarecontrol.h src/hardwarecontrol.cpp src/poweractions.h src/poweractions.cpp src/inputregion.h src/inputregion.cpp src/notifier.h src/notifier.cpp src/systemstatus.h src/systemstatus.cpp src/appconfig.h src/appconfig.cpp src/calendarsource.h src/calendarsource.cpp src/clipboardhistory.h src/clipboardhistory.cpp src/notesstore.h src/notesstore.cpp src/covercolor.h src/covercolor.cpp src/blursettings.h src/blursettings.cpp src/windowactivator.h src/windowactivator.cpp src/notificationwatcher.h src/notificationwatcher.cpp src/notificationlog.h src/notificationlog.cpp src/bluetoothwatcher.h src/bluetoothwatcher.cpp src/plasmasettings.h src/plasmasettings.cpp src/camerawatcher.h src/camerawatcher.cpp src/capslockwatcher.h src/capslockwatcher.cpp src/updateswatcher.h src/updateswatcher.cpp src/jobwatcher.h src/jobwatcher.cpp src/fullscreenwatcher.h src/fullscreenwatcher.cpp src/panelshortcut.h src/panelshortcut.cpp src/mpriseeks.h src/mpriseeks.cpp
    QML_FILES qml/UpdateCenter.qml qml/SearchPanel.qml qml/SearchSettings.qml qml/SmartBehavior.qml qml/SmartBehaviorSettings.qml qml/smartbehavior.js qml/PillButton.qml qml/PillSlider.qml qml/SegmentedPills.qml qml/SystemPanel.qml qml/WifiPanel.qml qml/IslandCharacter.qml qml/characters.js qml/CharacterWeather.qml qml/AudioSpectrumEdge.qml qml/PillWeather.qml qml/WeatherPage.qml qml/HardwareSlider.qml qml/FanCurveGraph.qml qml/HardwarePanel.qml qml/PowerPanel.qml qml/Main.qml qml/logic.js qml/PlayerSource.qml qml/MprisPlayers.qml qml/Bars.qml qml/Island.qml qml/ControlButton.qml qml/CoverArt.qml qml/MusicPlayer.qml qml/HomePanel.qml qml/TimerModel.qml qml/TimerCard.qml qml/QuickButtons.qml qml/weather.js qml/WeatherSource.qml qml/WeatherCard.qml qml/MonthCalendar.qml qml/UpNext.qml qml/MusicCard.qml qml/Prefs.qml qml/Tape.qml qml/TimerTab.qml qml/Pill.qml qml/PixelCat.qml qml/CharacterEyes.qml qml/IdleArt.qml qml/VolumeSlider.qml qml/Mixer.qml qml/SoundSource.qml qml/SettingsWindow.qml qml/ClipboardTab.qml qml/NotesTab.qml qml/AlertView.qml qml/ShelfTab.qml qml/ColorTab.qml qml/JobsModel.qml qml/NotificationHistory.qml qml/NotificationsTab.qml qml/LyricsSource.qml qml/LyricsView.qml qml/UpdatesTab.qml qml/Slide.qml qml/TourCard.qml qml/PillMenu.qml qml/PeekSeekBar.qml qml/LivePosition.qml qml/CoverFlyer.qml qml/BluetoothDevices.qml
)
target_include_directories(dynamic-island PRIVATE src)
qt_add_resources(dynamic-island "kwin" PREFIX "/" FILES data/kwin/fullscreen.js data/tabletka.svg)
qt_add_shaders(dynamic-island "shaders" PREFIX "/" FILES shaders/aurora.frag shaders/wave.frag shaders/fireflies.frag)
target_compile_definitions(dynamic-island PRIVATE TABLETKA_CPU_HELPER="${TABLETKA_CPU_HELPER_DIR}/tabletka-cpu-policy")
target_link_libraries(dynamic-island PRIVATE tabletka_update_client tabletka_update_linux tabletka_search tabletka_cpupolicy Qt6::Widgets Qt6::Quick Qt6::DBus Qt6::Network Qt6::Concurrent KF6::CalendarCore KF6::GuiAddons KF6::ConfigCore KF6::IdleTime KF6::GlobalAccel KF6::WindowSystem PkgConfig::DBUS1 PkgConfig::PULSE LayerShellQt::Interface)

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
qt_add_executable(tst_updateverification tests/cpp/tst_updateverification.cpp)
target_link_libraries(tst_updateverification PRIVATE tabletka_update_linux Qt6::Test)
add_test(NAME cpp_updateverification COMMAND tst_updateverification)
qt_add_executable(tst_appupdater tests/cpp/tst_appupdater.cpp src/update/linuxupdatetarget.cpp)
target_link_libraries(tst_appupdater PRIVATE tabletka_update_client tabletka_update_linux OpenSSL::Crypto Qt6::Test)
add_test(NAME cpp_appupdater COMMAND tst_appupdater)


qt_add_executable(tst_searchbackend tests/cpp/tst_searchbackend.cpp)
target_link_libraries(tst_searchbackend PRIVATE tabletka_search Qt6::Test Qt6::Widgets)
add_test(NAME cpp_searchbackend COMMAND dbus-run-session -- $<TARGET_FILE:tst_searchbackend>)
set_tests_properties(cpp_searchbackend PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# A private session bus, so the fake players never meet the real ones.
qt_add_executable(tst_mpriseeks tests/cpp/tst_mpriseeks.cpp src/mpriseeks.cpp src/mpriseeks.h)
target_include_directories(tst_mpriseeks PRIVATE src)
target_link_libraries(tst_mpriseeks PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_mpriseeks COMMAND dbus-run-session -- $<TARGET_FILE:tst_mpriseeks>)
qt_add_executable(tst_systemstatus tests/cpp/tst_systemstatus.cpp src/systemstatus.cpp src/systemstatus.h src/wifinetworks.cpp src/wifinetworks.h)
target_include_directories(tst_systemstatus PRIVATE src)
target_link_libraries(tst_systemstatus PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::IdleTime)
add_test(NAME cpp_systemstatus COMMAND tst_systemstatus)

qt_add_executable(tst_calendar tests/cpp/tst_calendar.cpp src/calendarsource.cpp src/calendarsource.h)
target_include_directories(tst_calendar PRIVATE src)
target_link_libraries(tst_calendar PRIVATE Qt6::Test Qt6::Network Qt6::Qml Qt6::Concurrent KF6::CalendarCore)
add_test(NAME cpp_calendar COMMAND tst_calendar)

qt_add_executable(tst_appconfig tests/cpp/tst_appconfig.cpp src/appconfig.cpp src/appconfig.h)
target_include_directories(tst_appconfig PRIVATE src)
target_link_libraries(tst_appconfig PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_appconfig COMMAND tst_appconfig)

qt_add_executable(tst_clipboard tests/cpp/tst_clipboard.cpp src/clipboardhistory.cpp src/clipboardhistory.h)
target_include_directories(tst_clipboard PRIVATE src)
target_link_libraries(tst_clipboard PRIVATE Qt6::Test Qt6::Gui Qt6::Qml KF6::GuiAddons)
add_test(NAME cpp_clipboard COMMAND tst_clipboard)

qt_add_executable(tst_notes tests/cpp/tst_notes.cpp src/notesstore.cpp src/notesstore.h)
target_include_directories(tst_notes PRIVATE src)
target_link_libraries(tst_notes PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_notes COMMAND tst_notes)


qt_add_executable(tst_covercolor tests/cpp/tst_covercolor.cpp src/covercolor.cpp src/covercolor.h)
target_include_directories(tst_covercolor PRIVATE src)
target_link_libraries(tst_covercolor PRIVATE Qt6::Test Qt6::Gui Qt6::Network Qt6::Qml)
add_test(NAME cpp_covercolor COMMAND tst_covercolor)

qt_add_executable(tst_blursettings tests/cpp/tst_blursettings.cpp src/blursettings.cpp src/blursettings.h)
target_include_directories(tst_blursettings PRIVATE src)
target_link_libraries(tst_blursettings PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::ConfigCore)
add_test(NAME cpp_blursettings COMMAND tst_blursettings)

qt_add_executable(tst_windowactivator tests/cpp/tst_windowactivator.cpp src/windowactivator.cpp src/windowactivator.h)
target_include_directories(tst_windowactivator PRIVATE src)
target_link_libraries(tst_windowactivator PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_windowactivator COMMAND tst_windowactivator)

qt_add_executable(tst_history tests/cpp/tst_history.cpp src/notificationlog.cpp src/notificationlog.h)
target_include_directories(tst_history PRIVATE src)
target_link_libraries(tst_history PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_history COMMAND tst_history)

qt_add_executable(tst_watchers tests/cpp/tst_watchers.cpp src/notificationwatcher.cpp src/notificationwatcher.h src/jobwatcher.cpp src/jobwatcher.h src/bluetoothwatcher.cpp src/bluetoothwatcher.h
    src/plasmasettings.cpp src/plasmasettings.h src/camerawatcher.cpp src/camerawatcher.h src/capslockwatcher.cpp src/capslockwatcher.h src/updateswatcher.cpp src/updateswatcher.h src/fullscreenwatcher.cpp src/fullscreenwatcher.h src/inputregion.cpp src/inputregion.h)
target_include_directories(tst_watchers PRIVATE src)
target_link_libraries(tst_watchers PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::ConfigCore KF6::WindowSystem PkgConfig::DBUS1 LayerShellQt::Interface)
add_test(NAME cpp_watchers COMMAND tst_watchers)
set_tests_properties(cpp_watchers PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

qt_add_executable(tst_poweractions tests/cpp/tst_poweractions.cpp src/poweractions.cpp src/poweractions.h)
target_include_directories(tst_poweractions PRIVATE src)
target_link_libraries(tst_poweractions PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_poweractions COMMAND dbus-run-session -- ${CMAKE_COMMAND} -E env TABLETKA_PRIVATE_POWER_TEST=1 $<TARGET_FILE:tst_poweractions>)

qt_add_executable(tst_hardwarecontrol tests/cpp/tst_hardwarecontrol.cpp src/hardwarecontrol.cpp src/hardwarecontrol.h)
target_include_directories(tst_hardwarecontrol PRIVATE src)
target_link_libraries(tst_hardwarecontrol PRIVATE tabletka_cpupolicy Qt6::Test Qt6::DBus Qt6::Qml Qt6::Concurrent)
add_test(NAME cpp_hardwarecontrol COMMAND tst_hardwarecontrol)

qt_add_executable(tst_audiospectrum tests/cpp/tst_audiospectrum.cpp src/audiospectrum.cpp src/audiospectrum.h)
target_include_directories(tst_audiospectrum PRIVATE src)
target_link_libraries(tst_audiospectrum PRIVATE Qt6::Test Qt6::Qml PkgConfig::PULSE)
add_test(NAME cpp_audiospectrum COMMAND tst_audiospectrum)
