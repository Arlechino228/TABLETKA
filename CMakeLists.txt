cmake_minimum_required(VERSION 3.24)
project(dynamic-island LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(WIN32)
    set(TABLETKA_VERSION "1.2.0-dev.7" CACHE STRING "TABLETKA Semantic Version")
else()
    set(TABLETKA_VERSION "1.1.0-dev.2" CACHE STRING "TABLETKA Semantic Version")
endif()
file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/data/update-public-key.hex" tabletka_release_key LIMIT_COUNT 1)
set(TABLETKA_UPDATE_PUBLIC_KEY "${tabletka_release_key}" CACHE STRING "Raw Ed25519 public key as 64 hex digits")
if(TABLETKA_UPDATE_PUBLIC_KEY)
    string(LENGTH "${TABLETKA_UPDATE_PUBLIC_KEY}" tabletka_key_length)
    if(NOT tabletka_key_length EQUAL 64 OR NOT TABLETKA_UPDATE_PUBLIC_KEY MATCHES "^[0-9a-fA-F]+$")
        message(FATAL_ERROR "TABLETKA_UPDATE_PUBLIC_KEY must contain 64 hex digits")
    endif()
endif()
if(NOT TABLETKA_VERSION MATCHES "^[0-9]+\\.[0-9]+\\.[0-9]+([-+][0-9A-Za-z.+-]+)?$")
    message(FATAL_ERROR "TABLETKA_VERSION must be a Semantic Version without the v prefix")
endif()
configure_file(src/updateproduct.h.in updateproduct.h @ONLY)
# Recompile consumers when only the configured version or signing key changes.
set_source_files_properties(
    src/appupdater.cpp src/updatehelper.cpp src/updateverification.cpp src/main.cpp src/windows/main.cpp
    PROPERTIES OBJECT_DEPENDS "${CMAKE_CURRENT_BINARY_DIR}/updateproduct.h")

# Qt dependencies shared by the application and its tests.
if(WIN32)
    find_package(Qt6 6.8 REQUIRED COMPONENTS Core Network Test)
else()
    find_package(Qt6 6.8 REQUIRED COMPONENTS Gui Quick QuickTest Network Widgets ShaderTools Concurrent Test)
    find_package(KF6CalendarCore REQUIRED)
endif()
find_package(OpenSSL 1.1.1 REQUIRED COMPONENTS Crypto)
find_package(LibArchive REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)

add_library(tabletka_update_core STATIC src/updateverification.cpp src/updateverification.h)
target_include_directories(tabletka_update_core PUBLIC src "${CMAKE_CURRENT_BINARY_DIR}")
target_link_libraries(tabletka_update_core PUBLIC Qt6::Core PRIVATE OpenSSL::Crypto)
set_target_properties(tabletka_update_core PROPERTIES POSITION_INDEPENDENT_CODE ON)

if(WIN32)
    add_library(tabletka_update_client STATIC src/update/appupdater.cpp src/update/appupdater.h)
    target_include_directories(tabletka_update_client PUBLIC src/update)
    target_link_libraries(tabletka_update_client PUBLIC tabletka_update_core Qt6::Network)
    if(MSVC)
        target_compile_options(tabletka_update_client PRIVATE /utf-8)
    endif()
    set(tabletka_updater_sources src/windows/windowsupdatetarget.cpp src/windows/windowsupdatetarget.h)
    set(tabletka_updater_library tabletka_update_client)
else()
    set(tabletka_updater_sources src/appupdater.h src/appupdater.cpp)
endif()

qt_add_executable(tabletka-update-helper src/updatehelper.cpp)
target_link_libraries(tabletka-update-helper PRIVATE tabletka_update_core LibArchive::LibArchive)
if(WIN32)
    set_target_properties(tabletka-update-helper PROPERTIES WIN32_EXECUTABLE ON)
    target_compile_definitions(tabletka-update-helper PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    if(MSVC)
        target_compile_options(tabletka-update-helper PRIVATE /utf-8)
    endif()
endif()

enable_testing()
qt_add_executable(tst_updateverification tests/cpp/tst_updateverification.cpp)
target_link_libraries(tst_updateverification PRIVATE Qt6::Test tabletka_update_core)
set_property(TARGET tst_updateverification PROPERTY QT_QML_MODULE_NO_IMPORT_SCAN TRUE)
add_test(NAME cpp_updateverification COMMAND tst_updateverification)

if(WIN32)
add_executable(tst_updateclient tests/cpp/tst_updateclient.cpp)
target_link_libraries(tst_updateclient PRIVATE tabletka_update_client Qt6::Test OpenSSL::Crypto)
add_test(NAME cpp_updateclient COMMAND tst_updateclient)
endif()

# The native target consumes the same signed update client and helper.
if(WIN32)
    add_subdirectory(native)
    return()
endif()

# Select the existing Linux backend, including its desktop integration.
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    find_package(Qt6 6.8 REQUIRED COMPONENTS DBus)
    find_package(KF6GuiAddons REQUIRED)
    find_package(KF6Config REQUIRED)
    find_package(KF6IdleTime REQUIRED)
    find_package(KF6GlobalAccel REQUIRED)
    find_package(KF6WindowSystem REQUIRED)
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(DBUS1 REQUIRED IMPORTED_TARGET dbus-1)
    pkg_check_modules(PULSE REQUIRED IMPORTED_TARGET libpulse)
    find_package(LayerShellQt REQUIRED)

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

    set(tabletka_platform_entry_point src/main.cpp)
    set(tabletka_media_players qml/MprisPlayers.qml)
    set(tabletka_sound_source qml/SoundSource.qml)
    set(tabletka_clipboard_backend src/clipboardplatformlinux.cpp)
    set(tabletka_clipboard_libraries KF6::GuiAddons)
    set(tabletka_platform_sources
        src/audiospectrum.h src/audiospectrum.cpp
        src/wifinetworks.h src/wifinetworks.cpp
        src/hardwarecontrol.h src/hardwarecontrol.cpp
        src/poweractions.h src/poweractions.cpp
        src/inputregion.h src/inputregion.cpp
        src/notifier.h src/notifier.cpp
        src/systemstatus.h src/systemstatus.cpp
        src/appconfig.cpp
        src/blursettings.h src/blursettings.cpp
        src/windowactivator.h src/windowactivator.cpp
        src/notificationwatcher.h src/notificationwatcher.cpp
        src/bluetoothwatcher.h src/bluetoothwatcher.cpp
        src/plasmasettings.h src/plasmasettings.cpp
        src/camerawatcher.h src/camerawatcher.cpp
        src/capslockwatcher.h src/capslockwatcher.cpp
        src/updateswatcher.h src/updateswatcher.cpp
        src/jobwatcher.h src/jobwatcher.cpp
        src/fullscreenwatcher.h src/fullscreenwatcher.cpp
        src/panelshortcut.h src/panelshortcut.cpp
        src/mpriseeks.h src/mpriseeks.cpp
    )
    set(tabletka_platform_libraries
        tabletka_cpupolicy
        Qt6::DBus
        KF6::ConfigCore
        KF6::IdleTime KF6::GlobalAccel KF6::WindowSystem
        PkgConfig::DBUS1 PkgConfig::PULSE LayerShellQt::Interface
    )
elseif(WIN32)
    find_package(KF6Kirigami REQUIRED)
    find_package(KF6IconThemes REQUIRED)
    set(tabletka_platform_entry_point src/windows/main.cpp)
    set(tabletka_platform_include_dir src/windows)
    set(tabletka_media_players qml/windows/MprisPlayers.qml)
    set(tabletka_sound_source qml/windows/SoundSource.qml)
    set(tabletka_clipboard_backend src/windows/clipboardplatform.cpp)
    set_source_files_properties(${tabletka_media_players} PROPERTIES QT_RESOURCE_ALIAS qml/MprisPlayers.qml)
    set_source_files_properties(${tabletka_sound_source} PROPERTIES QT_RESOURCE_ALIAS qml/SoundSource.qml)
    set(tabletka_platform_sources
        src/windows/appconfig.cpp
        src/searchbackend.cpp src/searchbackend.h
        src/windows/searchplatform.cpp src/windows/searchplatform.h
        src/windows/instancebroker.cpp src/windows/instancebroker.h
        src/windows/desktopservices.h src/windows/desktopservices.cpp
        src/windows/power.cpp
        src/windows/connectivity.cpp
        src/windows/windowshardwarecontrol.h src/windows/windowshardwarecontrol.cpp
        src/windows/asushardware.h src/windows/asushardware.cpp
        src/windows/asustransport.h src/windows/asustransport.cpp
        src/windows/asusfirmware.h src/windows/asusfirmware.cpp
        src/windows/mediaservices.h src/windows/mediaservices.cpp
        src/windows/audio.h src/windows/audio.cpp
        src/audiospectrum.h src/windows/audiospectrum.cpp
        src/windows/systemservices.h
    )
    set(tabletka_platform_libraries KF6::Kirigami KF6::IconThemes PowrProf User32 Gdi32 Dwmapi Shell32 Ole32 Uuid WindowsApp Wtsapi32 Advapi32 OleAut32 Wbemuuid Wlanapi Setupapi)
    # The source tree also contains Plasma-only QML files for the Linux build.
    set(tabletka_qml_options NO_IMPORT_SCAN)
else()
    message(FATAL_ERROR "TABLETKA currently provides Linux and Windows desktop backends.")
endif()

qt_add_executable(dynamic-island ${tabletka_platform_entry_point})
if(WIN32)
    enable_language(RC)
    set_target_properties(dynamic-island PROPERTIES WIN32_EXECUTABLE ON)
    target_sources(dynamic-island PRIVATE packaging/windows/tabletka.rc)
    target_include_directories(dynamic-island PRIVATE packaging/windows)
    target_compile_features(dynamic-island PRIVATE cxx_std_20)
    qt_add_resources(dynamic-island "windows_icon" PREFIX "/" BASE packaging/windows
        FILES packaging/windows/tabletka.ico)
    qt_add_resources(dynamic-island "windows_control_icons" PREFIX "/windows-icons" BASE qml/icons
        FILES qml/icons/appearance.svg qml/icons/character.svg qml/icons/effects.svg
              qml/icons/behaviour.svg qml/icons/smart.svg qml/icons/alerts.svg qml/icons/idle.svg
              qml/icons/calendar.svg qml/icons/weather.svg qml/icons/search.svg
              qml/icons/general.svg qml/icons/updates.svg qml/icons/battery.svg
              qml/icons/wifi.svg qml/icons/bluetooth.svg qml/icons/sound.svg
              qml/icons/power.svg qml/icons/lock.svg qml/icons/logout.svg
              qml/icons/back.svg qml/icons/folder.svg qml/icons/up.svg qml/icons/image.svg
              qml/icons/trash.svg qml/icons/help.svg)
    target_compile_definitions(dynamic-island PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    if(MSVC)
        target_compile_options(dynamic-island PRIVATE /utf-8 /bigobj)
        if(DEFINED ENV{WindowsSdkDir} AND DEFINED ENV{WindowsSDKVersion})
            file(TO_CMAKE_PATH "$ENV{WindowsSdkDir}/Include/$ENV{WindowsSDKVersion}/cppwinrt" tabletka_cppwinrt)
            target_include_directories(dynamic-island SYSTEM PRIVATE "${tabletka_cppwinrt}")
        endif()
    endif()
endif()
qt_add_qml_module(dynamic-island
    URI Island
    ${tabletka_qml_options}
    RESOURCES qml/fan.svg qml/charging.svg qml/raindrop.svg qml/snowflake.svg
    SOURCES
        ${tabletka_updater_sources}
        src/notesstore.h src/notesstore.cpp
        src/covercolor.h src/covercolor.cpp
        src/notificationlog.h src/notificationlog.cpp
        src/appconfig.h src/appconfigstorage.cpp
        src/spectrumanalyzer.h src/spectrumanalyzer.cpp
        src/calendarsource.h src/calendarsource.cpp
        src/clipboardhistory.h src/clipboardhistory.cpp src/clipboardplatform.h
        ${tabletka_clipboard_backend}
        ${tabletka_platform_sources}
    QML_FILES qml/SmartBehavior.qml qml/SmartBehaviorSettings.qml qml/smartbehavior.js qml/SearchPanel.qml qml/SearchSettings.qml qml/UpdateCenter.qml qml/PillButton.qml qml/PillSlider.qml qml/SegmentedPills.qml qml/SystemPanel.qml qml/WifiPanel.qml qml/IslandCharacter.qml qml/characters.js qml/CharacterWeather.qml qml/AudioSpectrumEdge.qml qml/PillWeather.qml qml/WeatherPage.qml qml/HardwareSlider.qml qml/FanCurveGraph.qml qml/HardwarePanel.qml qml/WindowsHardwarePanel.qml qml/PowerPanel.qml qml/Main.qml qml/logic.js qml/PlayerSource.qml ${tabletka_media_players} qml/Bars.qml qml/Island.qml qml/ControlButton.qml qml/CoverArt.qml qml/MusicPlayer.qml qml/HomePanel.qml qml/TimerModel.qml qml/TimerCard.qml qml/QuickButtons.qml qml/weather.js qml/WeatherSource.qml qml/WeatherCard.qml qml/MonthCalendar.qml qml/UpNext.qml qml/MusicCard.qml qml/Prefs.qml qml/Tape.qml qml/TimerTab.qml qml/Pill.qml qml/PixelCat.qml qml/CharacterEyes.qml qml/IdleArt.qml qml/VolumeSlider.qml qml/Mixer.qml ${tabletka_sound_source} qml/SettingsWindow.qml qml/ClipboardTab.qml qml/NotesTab.qml qml/AlertView.qml qml/ShelfTab.qml qml/ColorTab.qml qml/JobsModel.qml qml/NotificationHistory.qml qml/NotificationsTab.qml qml/LyricsSource.qml qml/LyricsView.qml qml/UpdatesTab.qml qml/Slide.qml qml/TourCard.qml qml/PillMenu.qml qml/PeekSeekBar.qml qml/LivePosition.qml qml/CoverFlyer.qml qml/BluetoothDevices.qml
)
target_include_directories(dynamic-island PRIVATE src ${tabletka_platform_include_dir})
qt_add_shaders(dynamic-island "shaders" PREFIX "/" FILES shaders/aurora.frag shaders/wave.frag shaders/fireflies.frag)
target_link_libraries(dynamic-island PRIVATE
    Qt6::Widgets Qt6::Quick Qt6::Network Qt6::Concurrent KF6::CalendarCore tabletka_update_core ${tabletka_updater_library}
    ${tabletka_clipboard_libraries}
    ${tabletka_platform_libraries}
)

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    qt_add_resources(dynamic-island "kwin" PREFIX "/" FILES data/kwin/fullscreen.js)
    target_compile_definitions(dynamic-island PRIVATE TABLETKA_CPU_HELPER="${TABLETKA_CPU_HELPER_DIR}/tabletka-cpu-policy")
endif()

install(TARGETS dynamic-island)
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    configure_file(data/dynamic-island.desktop.in dynamic-island.desktop @ONLY)
    install(FILES ${CMAKE_BINARY_DIR}/dynamic-island.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
endif()





qt_add_executable(tst_notes tests/cpp/tst_notes.cpp src/notesstore.cpp src/notesstore.h)
target_include_directories(tst_notes PRIVATE src)
target_link_libraries(tst_notes PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_notes COMMAND tst_notes)

qt_add_executable(tst_covercolor tests/cpp/tst_covercolor.cpp src/covercolor.cpp src/covercolor.h)
target_include_directories(tst_covercolor PRIVATE src)
target_link_libraries(tst_covercolor PRIVATE Qt6::Test Qt6::Gui Qt6::Network Qt6::Qml)
add_test(NAME cpp_covercolor COMMAND tst_covercolor)

qt_add_executable(tst_history tests/cpp/tst_history.cpp src/notificationlog.cpp src/notificationlog.h)
target_include_directories(tst_history PRIVATE src)
target_link_libraries(tst_history PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_history COMMAND tst_history)

qt_add_executable(tst_calendar tests/cpp/tst_calendar.cpp src/calendarsource.cpp src/calendarsource.h)
target_include_directories(tst_calendar PRIVATE src)
target_link_libraries(tst_calendar PRIVATE Qt6::Test Qt6::Network Qt6::Qml Qt6::Concurrent KF6::CalendarCore)
add_test(NAME cpp_calendar COMMAND tst_calendar)

qt_add_executable(tst_clipboard tests/cpp/tst_clipboard.cpp src/clipboardhistory.cpp src/clipboardhistory.h ${tabletka_clipboard_backend})
target_include_directories(tst_clipboard PRIVATE src)
target_link_libraries(tst_clipboard PRIVATE Qt6::Test Qt6::Gui Qt6::Qml ${tabletka_clipboard_libraries})
add_test(NAME cpp_clipboard COMMAND tst_clipboard)

qt_add_executable(tst_audiospectrum tests/cpp/tst_audiospectrum.cpp src/spectrumanalyzer.cpp)
target_include_directories(tst_audiospectrum PRIVATE src)
target_link_libraries(tst_audiospectrum PRIVATE Qt6::Test)
add_test(NAME cpp_audiospectrum COMMAND tst_audiospectrum)

if(WIN32)
    qt_add_executable(tst_searchbackend tests/cpp/tst_searchbackend.cpp src/searchbackend.cpp src/searchbackend.h
        src/windows/searchplatform.cpp src/windows/searchplatform.h)
    target_include_directories(tst_searchbackend PRIVATE src)
    target_compile_definitions(tst_searchbackend PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_link_libraries(tst_searchbackend PRIVATE Qt6::Test Qt6::Gui Qt6::Concurrent Shell32 Ole32 Uuid)
    if(MSVC)
        target_compile_options(tst_searchbackend PRIVATE /utf-8)
    endif()
    add_test(NAME cpp_searchbackend COMMAND tst_searchbackend)
    qt_add_executable(tst_windowshardware tests/cpp/tst_windowshardware.cpp
        src/windows/asushardware.cpp src/windows/asushardware.h
        src/windows/asustransport.cpp src/windows/asustransport.h
        src/windows/asusfirmware.cpp src/windows/asusfirmware.h
        src/windows/windowshardwarecontrol.cpp src/windows/windowshardwarecontrol.h
        src/windows/appconfig.cpp src/appconfigstorage.cpp src/appconfig.h)
    target_include_directories(tst_windowshardware PRIVATE src src/windows)
    target_compile_features(tst_windowshardware PRIVATE cxx_std_20)
    target_compile_definitions(tst_windowshardware PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_link_libraries(tst_windowshardware PRIVATE Qt6::Test Qt6::Gui Qt6::Qml
        PowrProf Advapi32 Gdi32 Ole32 OleAut32 Uuid Wbemuuid)
    set_property(TARGET tst_windowshardware PROPERTY QT_QML_MODULE_NO_IMPORT_SCAN TRUE)
    if(MSVC)
        target_compile_options(tst_windowshardware PRIVATE /utf-8)
    endif()
    add_test(NAME cpp_windowshardware COMMAND tst_windowshardware)
    set(hardware_tools tst_asustransport)
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/tools/tabletka_hardware_probe.cpp")
        list(APPEND hardware_tools tabletka_hardware_probe)
    endif()
    foreach(tool IN LISTS hardware_tools)
        if(tool STREQUAL "tabletka_hardware_probe")
            set(tool_main tools/tabletka_hardware_probe.cpp)
            set(tool_qt Qt6::Core)
        else()
            set(tool_main tests/cpp/tst_asustransport.cpp)
            set(tool_qt Qt6::Test)
        endif()
        qt_add_executable(${tool} ${tool_main} src/windows/asushardware.cpp
            src/windows/asustransport.cpp src/windows/asusfirmware.cpp)
        target_include_directories(${tool} PRIVATE src/windows)
        target_compile_features(${tool} PRIVATE cxx_std_20)
        target_compile_definitions(${tool} PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
        target_link_libraries(${tool} PRIVATE ${tool_qt} PowrProf Advapi32 Gdi32 Ole32 OleAut32 Uuid Wbemuuid)
        set_property(TARGET ${tool} PROPERTY QT_QML_MODULE_NO_IMPORT_SCAN TRUE)
        if(MSVC)
            target_compile_options(${tool} PRIVATE /utf-8)
        endif()
    endforeach()
    add_test(NAME cpp_asustransport COMMAND tst_asustransport)

    foreach(test_target IN ITEMS tst_notes tst_covercolor tst_history tst_calendar tst_clipboard tst_audiospectrum)
        set_property(TARGET ${test_target} PROPERTY QT_QML_MODULE_NO_IMPORT_SCAN TRUE)
    endforeach()
    find_program(QMLTESTRUNNER qmltestrunner HINTS ${QT6_INSTALL_PREFIX}/${QT6_INSTALL_BINS} REQUIRED)
    foreach(suite IN ITEMS logic mixer pixelcat prefs settings weather smartbehavior searchpanel windowshardwarepanel windowspowerpanel windowsquickpanels)
        add_test(NAME qml_${suite} COMMAND ${QMLTESTRUNNER} -input
            "${CMAKE_CURRENT_SOURCE_DIR}/tests/tst_${suite}.qml")
        set_tests_properties(qml_${suite} PROPERTIES ENVIRONMENT
            "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_QUICK_CONTROLS_STYLE=Basic")
    endforeach()
endif()

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    # The current QML suite uses the Linux desktop integrations.
    find_program(QMLTESTRUNNER qmltestrunner HINTS ${QT6_INSTALL_PREFIX}/${QT6_INSTALL_BINS} /usr/lib/qt6/bin REQUIRED)
    add_test(NAME qml COMMAND ${QMLTESTRUNNER} -input ${CMAKE_SOURCE_DIR}/tests -import ${CMAKE_BINARY_DIR})
    # Hidden window: the tests simulate the mouse, and a visible one pops up on screen and catches the real pointer.
    set_tests_properties(qml PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

    # A private session bus, so the fake players never meet the real ones.
    qt_add_executable(tst_mpriseeks tests/cpp/tst_mpriseeks.cpp src/mpriseeks.cpp src/mpriseeks.h)
    target_include_directories(tst_mpriseeks PRIVATE src)
    target_link_libraries(tst_mpriseeks PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
    add_test(NAME cpp_mpriseeks COMMAND dbus-run-session -- $<TARGET_FILE:tst_mpriseeks>)

    qt_add_executable(tst_systemstatus tests/cpp/tst_systemstatus.cpp src/systemstatus.cpp src/systemstatus.h src/wifinetworks.cpp src/wifinetworks.h)
    target_include_directories(tst_systemstatus PRIVATE src)
    target_link_libraries(tst_systemstatus PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::IdleTime)
    add_test(NAME cpp_systemstatus COMMAND tst_systemstatus)

    qt_add_executable(tst_appconfig tests/cpp/tst_appconfig.cpp src/appconfig.cpp src/appconfigstorage.cpp src/appconfig.h)
    target_include_directories(tst_appconfig PRIVATE src)
    target_link_libraries(tst_appconfig PRIVATE Qt6::Test Qt6::Qml)
    add_test(NAME cpp_appconfig COMMAND tst_appconfig)

    qt_add_executable(tst_blursettings tests/cpp/tst_blursettings.cpp src/blursettings.cpp src/blursettings.h)
    target_include_directories(tst_blursettings PRIVATE src)
    target_link_libraries(tst_blursettings PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::ConfigCore)
    add_test(NAME cpp_blursettings COMMAND tst_blursettings)

    qt_add_executable(tst_windowactivator tests/cpp/tst_windowactivator.cpp src/windowactivator.cpp src/windowactivator.h)
    target_include_directories(tst_windowactivator PRIVATE src)
    target_link_libraries(tst_windowactivator PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
    add_test(NAME cpp_windowactivator COMMAND tst_windowactivator)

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

endif()
