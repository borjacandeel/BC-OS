cmake_minimum_required(VERSION 3.21)
project(bc-shell VERSION 0.4.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Qml Quick Network DBus LinguistTools Test)
find_package(LayerShellQt QUIET)
find_library(PAM_LIBRARY pam REQUIRED)
qt_standard_project_setup()

# Optimización entre archivos (LTO): el programa ocupa un 17 % menos (24,6 → 20,3 MB) y tarda lo mismo. En las compilaciones
# que se publican (build-shell.sh, build-repo.sh); en desarrollo no, para enlazar rápido
option(BC_LTO "Optimización entre archivos al enlazar" OFF)
if(BC_LTO AND CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
    add_compile_options(-flto=auto)
    add_link_options(-flto=auto)
endif()
add_library(bccommon STATIC src/appconfig.h src/appconfig.cpp src/appsettings.h src/appsettings.cpp src/powercontrol.h src/powercontrol.cpp src/telon.h src/telon.cpp
    src/userlist.h src/userlist.cpp)
target_link_libraries(bccommon PUBLIC Qt6::Core Qt6::Gui)

# BC Adaptive Renderer (lado Qt): backend de Qt Quick, nivel de calidad y medida de fotogramas en cada proceso BC
add_library(bcrender STATIC src/renderengine.h src/renderengine.cpp)
target_link_libraries(bcrender PUBLIC Qt6::Core Qt6::Gui Qt6::Quick Qt6::DBus)

qt_add_executable(bc-shell src/main.cpp src/photos.h src/photos.cpp src/photoedit.h src/photoedit.cpp src/burstmouse.h src/pasofijo.h src/dragtrack.h src/nightlight.h src/nightlight.cpp src/roundview.h src/roundview.cpp src/shadowframe.h src/shadowframe.cpp src/capslock.h src/miniprovider.h src/miniprovider.cpp src/iconshape.cpp src/launcher.h src/launcher.cpp src/espera.h src/espera.cpp src/filebrowser.h src/filebrowser.cpp src/filework.h src/filework.cpp
    src/camera.h src/camera.cpp src/camfx.h src/camfx.cpp
    src/html/page.h src/htmlview.h src/htmlview.cpp src/mail.h src/mail.cpp src/mailwatch.h src/contacts.h src/contacts.cpp src/usage.h src/usage.cpp src/dictation.h src/dictation.cpp src/speechtext.h src/speechtext.cpp src/contactsync.h src/contactsync.cpp src/syncutil.h src/vcard.h src/vcard.cpp src/davclient.h src/davclient.cpp src/richedit.h src/richedit.cpp src/mime.h src/mime.cpp src/db.h src/db.cpp src/mailstore.h src/mailstore.cpp
    src/passwords.h src/passwords.cpp src/otp.h src/otp.cpp src/qrcode.h src/qrcode.cpp src/firefoxdata.h src/firefoxdata.cpp src/keychain.h src/keychain.cpp src/pamauth.h src/pamauth.cpp src/systemstatus.h src/systemstatus.cpp src/sysbus.h src/sysbus.cpp src/mpris.h src/mpris.cpp src/volumes.h src/volumes.cpp src/pointer.h src/pointer.cpp src/proc.h src/ipp.h src/ipp.cpp src/printers.h src/printers.cpp src/vpn.h src/vpn.cpp src/backup.h src/backup.cpp src/firewall.h src/firewall.cpp src/peek.h src/peek.cpp src/pulse.h src/pulse.cpp
    src/notifications.h src/notifications.cpp src/sysmonitor.h src/sysmonitor.cpp src/appindex.h src/appindex.cpp src/packagestore.h src/packagestore.cpp
    src/swaycontrol.h src/swaycontrol.cpp src/sessionlist.h src/sessionlist.cpp src/clipboardhistory.h src/clipboardhistory.cpp src/updatechecker.h src/updatechecker.cpp src/layerhelper.h src/layerhelper.cpp src/applink.h src/applink.cpp src/shellcontrol.h src/shellcontrol.cpp src/globalmenu.h src/globalmenu.cpp src/imagelab.h src/imagelab.cpp src/photos.h src/photos.cpp src/photoedit.h src/photoedit.cpp src/tinynet.h src/tinynet.cpp src/polkitagent.h src/polkitagent.cpp src/fingerprints.h src/fingerprints.cpp src/nearbyshare.h src/nearbyshare.cpp src/audiotags.h src/audiotags.cpp src/coverprovider.h src/coverprovider.cpp src/glassprovider.h src/glassprovider.cpp src/genieitem.h src/minimonth.h src/genieitem.cpp src/geniemesh.h src/geniemesh.cpp src/fileindex.h src/fileindex.cpp src/desktopdata.h src/desktopdata.cpp src/agenda.h src/agenda.cpp src/accounts.h src/accounts.cpp src/ical.h src/ical.cpp src/icalmap.cpp src/installer.h src/installer.cpp src/portal.h src/portal.cpp src/weather.h src/weather.cpp)

set(BC_QML_FILES
    qml/Panel.qml qml/Taskbar.qml qml/StartMenu.qml qml/Widgets.qml qml/Welcome.qml qml/SlideIn.qml qml/WindowChrome.qml qml/Osd.qml qml/ClipboardPopup.qml qml/LayerWindow.qml qml/UiState.qml qml/AppMenus.qml qml/MenuPopup.qml qml/OverlayScroll.qml qml/ForceQuit.qml qml/AboutApp.qml qml/EmojiPicker.qml qml/Lazy.qml qml/Linger.qml qml/ScreenshotPanel.qml qml/FilesApp.qml
    qml/Theme.qml qml/Icons.qml qml/IconCache.qml qml/Icon.qml qml/Wallpaper.qml
    qml/TopBar.qml qml/Dock.qml qml/AppIcon.qml
    qml/FileGlyph.qml qml/EjectGlyph.qml qml/EdgeFade.qml qml/QuickLookCard.qml qml/ControlCenter.qml qml/NotificationCard.qml qml/SwipeAway.qml qml/LongText.qml qml/NotifIcon.qml qml/NotifButtons.qml qml/Brand.qml
    qml/LoginPanel.qml qml/Avatar.qml qml/KeyFocus.qml qml/EmptyState.qml qml/Spinner.qml qml/WorkProgress.qml qml/SheetScrim.qml qml/CapsMark.qml qml/RoundGrad.qml qml/Swap.qml qml/Line.qml qml/Keyed.qml qml/FluidList.qml qml/IconFade.qml qml/CountText.qml qml/FadeImage.qml qml/FieldHint.qml qml/TextFade.qml qml/Desplegable.qml qml/Tip.qml qml/Glint.qml qml/EyeDropper.qml qml/PowerButton.qml qml/PowerDialog.qml qml/BigClock.qml qml/LockScreen.qml
    qml/Splash.qml qml/AppWindow.qml qml/Preparado.qml qml/MonitorApp.qml qml/SettingsApp.qml qml/SettingsPopMenu.qml qml/SettingsGeneral.qml qml/SettingsAppearance.qml qml/SettingsAccessibility.qml qml/SettingsMenuBar.qml qml/SettingsDock.qml qml/SettingsWallpaper.qml qml/SettingsWifi.qml qml/SettingsBluetooth.qml qml/SettingsDisplays.qml qml/SettingsKeyboard.qml qml/SettingsDateTime.qml qml/SettingsNotifications.qml qml/SettingsSound.qml qml/SettingsNetwork.qml qml/SettingsVpn.qml qml/SettingsFirewall.qml qml/SettingsPrinters.qml qml/SettingsBackup.qml qml/SettingsAccounts.qml qml/SettingsUsage.qml qml/SettingsActivity.qml qml/SettingsLimits.qml qml/SettingsDowntime.qml qml/SettingsAllowed.qml qml/SettingsEnergy.qml qml/SettingsUsers.qml qml/SettingsUpdate.qml qml/SettingsLogin.qml qml/SettingsSnapshots.qml qml/SettingsPerformance.qml qml/SettingsNearby.qml qml/SettingsFingerprint.qml qml/SettingsAbout.qml qml/SettingsStorage.qml qml/SettingsLanguage.qml qml/LauncherPanel.qml qml/StoreApp.qml
    qml/Glass.qml qml/Glide.qml qml/MenuBar.qml qml/DesktopWidgets.qml qml/DockGG.qml qml/ControlCenterGG.qml
    qml/NotificationCenter.qml qml/UsageChart.qml qml/UsageSheet.qml qml/UsageIcon.qml qml/UsageShield.qml qml/AppChecklist.qml qml/CodeField.qml qml/WeatherCard.qml qml/CoverArt.qml qml/NetInfo.qml qml/FileSheet.qml qml/RenameField.qml qml/SheetField.qml qml/SheetGuard.qml qml/RenameSheet.qml qml/PrintSheet.qml qml/PrintLater.qml qml/PhotosApp.qml
        qml/PicFade.qml qml/Under.qml qml/BackupApp.qml qml/PasswordsApp.qml qml/CameraApp.qml qml/MailApp.qml qml/MailRow.qml qml/MailCard.qml qml/MailFile.qml qml/MailCompose.qml qml/AddressField.qml qml/Face.qml qml/ContactsApp.qml qml/NameSheet.qml qml/DictationPill.qml qml/PasswordSheet.qml qml/CodeSheet.qml qml/BringSheet.qml qml/QrSheet.qml qml/BigText.qml qml/DiskSheet.qml qml/SheetCard.qml qml/FormField.qml qml/PushBtn.qml qml/SiteTile.qml qml/CodeRing.qml qml/UnlockView.qml qml/Switch.qml qml/Pick.qml qml/WhenField.qml qml/AskSheet.qml qml/EventEditor.qml qml/ReminderInfo.qml qml/AccountSheet.qml qml/AccountLater.qml qml/AccountTile.qml qml/PhotoViewer.qml qml/PhotoEditor.qml qml/PhotoSlider.qml qml/PhotoCrop.qml qml/GoToSheet.qml qml/NowPlaying.qml qml/BatteryRings.qml qml/CalendarCard.qml qml/SkipGlyph.qml qml/Spotlight.qml qml/Launchpad.qml qml/Genie.qml qml/SnapFrame.qml qml/FilesTreeRows.qml qml/FileRow.qml qml/PopMenu.qml qml/ImageTools.qml qml/MemoriesView.qml qml/HudButton.qml qml/AuthDialog.qml qml/NearbyPanel.qml qml/NearbyCard.qml qml/AssistantCore.qml qml/Confetti.qml qml/WhatsNew.qml qml/AssistantPanel.qml qml/asistente.js qml/AnimatedWallpaper.qml qml/Screensaver.qml qml/MissionControl.qml qml/AppSwitcher.qml qml/DesktopIcons.qml qml/DeskLabel.qml qml/CalculatorApp.qml qml/NotesApp.qml qml/PreviewApp.qml qml/RemindersApp.qml qml/CalendarApp.qml qml/SidebarGlass.qml qml/MusicApp.qml qml/InstallerApp.qml qml/TextCursor.qml qml/FieldInset.qml qml/StageStrip.qml qml/ChooserApp.qml qml/Popover.qml qml/Stepper.qml qml/ToolBtn.qml qml/Segmented.qml qml/ColorPicker.qml qml/ColorWell.qml qml/FontPicker.qml qml/ClockApp.qml qml/LiveIcon.qml qml/TabularText.qml)
set(BC_GREETER_QML qml/Greeter.qml qml/LoginPanel.qml qml/Avatar.qml qml/PicFade.qml qml/KeyFocus.qml qml/EmptyState.qml qml/Spinner.qml qml/WorkProgress.qml qml/SheetScrim.qml qml/CapsMark.qml qml/RoundGrad.qml qml/Tip.qml qml/Glint.qml qml/EyeDropper.qml qml/PowerButton.qml qml/PowerDialog.qml qml/BigClock.qml qml/Swap.qml qml/TextFade.qml qml/CountText.qml qml/FieldHint.qml
    qml/Theme.qml qml/Icons.qml qml/IconCache.qml qml/Icon.qml qml/Wallpaper.qml qml/Brand.qml qml/UiState.qml qml/AppMenus.qml qml/TextCursor.qml)
foreach(f ${BC_QML_FILES} qml/Greeter.qml)
    get_filename_component(n ${f} NAME)
    set_source_files_properties(${f} PROPERTIES QT_RESOURCE_ALIAS ${n})
endforeach()
set_source_files_properties(qml/Theme.qml qml/Icons.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
set_source_files_properties(qml/IconCache.qml qml/UiState.qml qml/AppMenus.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(bc-shell
    URI BCShell
    VERSION 1.0
    QML_FILES ${BC_QML_FILES}
    RESOURCES assets/BC-logo-blanco.svg assets/BC-logo-oscuro.svg assets/wallpaper-default.png assets/wallpaper-login.png assets/window-shadow.png
)

# Bucles de cálculo de las herramientas de imagen: vectorizados aunque el resto vaya con -O2
set_source_files_properties(src/tinynet.cpp src/imagelab.cpp PROPERTIES COMPILE_OPTIONS "-O3")

qt_add_translations(bc-shell
    TS_FILES i18n/bcshell_es_ES.ts i18n/bcshell_en.ts
    RESOURCE_PREFIX /i18n
)

file(GLOB BC_APPICON_FILES CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/assets/apps/*.svg)
file(GLOB BC_ICON_FILES CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/assets/icons/*.svg)
qt_add_resources(bc-shell bcicons PREFIX /BCShell/icons BASE ${CMAKE_CURRENT_SOURCE_DIR}/assets/icons FILES ${BC_ICON_FILES})
qt_add_resources(bc-shell bcappicons PREFIX /BCShell/apps BASE ${CMAKE_CURRENT_SOURCE_DIR}/assets/apps FILES ${BC_APPICON_FILES})

target_link_libraries(bc-shell PRIVATE bccommon bcrender Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus Qt6::Network ${PAM_LIBRARY} ${CMAKE_DL_LIBS})
if(LayerShellQt_FOUND)
    target_link_libraries(bc-shell PRIVATE LayerShellQt::Interface)
    target_compile_definitions(bc-shell PRIVATE BC_HAVE_LAYERSHELL)
    message(STATUS "layer-shell-qt: sí")
else()
    message(WARNING "layer-shell-qt no encontrado: el panel no podrá usar wlr-layer-shell")
endif()

# Sonido directo con PipeWire/PulseAudio (sin él se usan wpctl y pactl)
find_package(PkgConfig QUIET)
if(PkgConfig_FOUND)
    pkg_check_modules(PULSE QUIET IMPORTED_TARGET libpulse)
endif()
if(TARGET PkgConfig::PULSE)
    target_link_libraries(bc-shell PRIVATE PkgConfig::PULSE)
    target_compile_definitions(bc-shell PRIVATE BC_HAVE_PULSE)
else()
    message(WARNING "libpulse no encontrado: el volumen se consultará con wpctl")
endif()

# Zona opaca de cada ventana, para que el compositor no dibuje lo que tapa (LayerHelper::setOpaque)
if(PkgConfig_FOUND)
    pkg_check_modules(WLCLIENT QUIET IMPORTED_TARGET wayland-client)
endif()
# Turno de noche: curvas de color de cada pantalla (NightLight); sin wayland-client, velo ámbar
if(TARGET PkgConfig::WLCLIENT)
    target_link_libraries(bc-shell PRIVATE PkgConfig::WLCLIENT)
    target_compile_definitions(bc-shell PRIVATE BC_HAVE_GAMMA)
endif()
if(NOT TARGET Qt6::GuiPrivate AND Qt6_VERSION VERSION_GREATER_EQUAL 6.10)
    find_package(Qt6 QUIET OPTIONAL_COMPONENTS GuiPrivate)
endif()
# Ubuntu define Qt6::GuiPrivate aunque falten las cabeceras (qt6-base-private-dev): se prueba a compilar
if(TARGET PkgConfig::WLCLIENT AND TARGET Qt6::GuiPrivate)
    include(CheckCXXSourceCompiles)
    set(CMAKE_REQUIRED_LIBRARIES Qt6::GuiPrivate Qt6::Gui)
    check_cxx_source_compiles("#include <qpa/qplatformnativeinterface.h>\nint main() { return 0; }" BC_QT_PRIVADAS)
    unset(CMAKE_REQUIRED_LIBRARIES)
endif()
if(BC_QT_PRIVADAS)
    # Solo las cabeceras privadas: no se enlaza ningún símbolo privado de Qt
    target_include_directories(bc-shell PRIVATE $<TARGET_PROPERTY:Qt6::GuiPrivate,INTERFACE_INCLUDE_DIRECTORIES>)
    target_link_libraries(bc-shell PRIVATE PkgConfig::WLCLIENT)
    target_compile_definitions(bc-shell PRIVATE BC_HAVE_OPAQUE)
    message(STATUS "zona opaca de las ventanas: sí")
else()
    message(WARNING "Sin wayland-client o cabeceras privadas de Qt Gui: el compositor dibujará también lo que tapan las ventanas")
endif()

# Greeter para greetd
qt_add_executable(bc-greeter src/greeter_main.cpp src/capslock.h src/glassprovider.h src/glassprovider.cpp src/greetd.h src/greetd.cpp src/sessionlist.h src/sessionlist.cpp)
qt_add_qml_module(bc-greeter
    URI BCShell
    VERSION 1.0
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/greeter_qml/BCShell
    QML_FILES ${BC_GREETER_QML}
    RESOURCES assets/BC-logo-blanco.svg assets/wallpaper-default.png assets/wallpaper-login.png
)
qt_add_translations(bc-greeter
    TS_FILES i18n/bcshell_es_ES.ts i18n/bcshell_en.ts
    RESOURCE_PREFIX /i18n
)
qt_add_resources(bc-greeter bcicons_g PREFIX /BCShell/icons BASE ${CMAKE_CURRENT_SOURCE_DIR}/assets/icons FILES ${BC_ICON_FILES})
target_link_libraries(bc-greeter PRIVATE bccommon bcrender Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Network)
install(TARGETS bc-shell bc-greeter RUNTIME DESTINATION bin)
install(FILES assets/modelos/u2netp.bin DESTINATION share/bc/modelos)     # red que separa el sujeto de una foto (2 MB: fuera del programa)
# Prueba rápida de la gráfica: bc-session elige con ella el compositor
find_library(BC_EGL EGL)
find_library(BC_GLES GLESv2)
find_path(BC_EGL_H EGL/eglext.h)
if(BC_EGL AND BC_GLES AND BC_EGL_H)
    enable_language(C)
    add_executable(bc-prueba-gpu gpu/prueba.c)
    target_link_libraries(bc-prueba-gpu PRIVATE ${BC_EGL} ${BC_GLES})
    install(TARGETS bc-prueba-gpu RUNTIME DESTINATION lib/bc)
endif()
# Mantiene la imagen en pantalla al pasar del login al escritorio y al revés
find_library(BC_DRM drm)
find_path(BC_DRM_H xf86drmMode.h)
find_path(BC_DRM_K drm_fourcc.h PATH_SUFFIXES libdrm)
if(BC_DRM AND BC_DRM_H AND BC_DRM_K)
    enable_language(C)
    add_executable(bc-telon telon/bc-telon.c)
    target_include_directories(bc-telon PRIVATE ${BC_DRM_H} ${BC_DRM_K})
    target_link_libraries(bc-telon PRIVATE ${BC_DRM})
    install(TARGETS bc-telon RUNTIME DESTINATION lib/bc)
endif()
add_executable(bc-x11-area x11/area.cpp)   # sesión bspwm: hueco de la barra para los iconos del escritorio
target_link_libraries(bc-x11-area PRIVATE ${CMAKE_DL_LIBS})
install(TARGETS bc-x11-area RUNTIME DESTINATION lib/bc)

# Apps GTK 3 de terceros (Mousepad…): las cuatro esquinas redondeadas sin necesitar 3D (GTK_MODULES=bc-esquinas)
enable_language(C)
if(PkgConfig_FOUND)
    pkg_check_modules(GTK3 QUIET IMPORTED_TARGET gtk+-3.0 gmodule-2.0)
endif()
if(TARGET PkgConfig::GTK3)
    add_library(bc-esquinas MODULE esquinas/bc-esquinas.c esquinas/dialogos.c)
    target_link_libraries(bc-esquinas PRIVATE PkgConfig::GTK3)
    install(TARGETS bc-esquinas LIBRARY DESTINATION lib/gtk-3.0/modules)
else()
    message(WARNING "gtk3 no encontrado: las apps GTK 3 de terceros no llevarán las esquinas de abajo redondeadas")
endif()

# Apps Qt de terceros (VLC, KeePassXC…): marco propio con las cuatro esquinas redondeadas (QT_WAYLAND_DECORATION=bc)
if(Qt6_VERSION VERSION_GREATER_EQUAL 6.10)     # antes no sirve, y el paquete de Ubuntu ARM64 aborta con solo buscarlo
    find_package(Qt6 QUIET OPTIONAL_COMPONENTS WaylandClient WaylandClientPrivate)
endif()
if(TARGET Qt6::WaylandClientPrivate)
    add_library(bc-decoracion MODULE esquinas/bc-decoracion.cpp)
    set_target_properties(bc-decoracion PROPERTIES AUTOMOC ON PREFIX "lib")
    target_link_libraries(bc-decoracion PRIVATE Qt6::Core Qt6::Gui Qt6::GuiPrivate Qt6::WaylandClientPrivate)
    install(TARGETS bc-decoracion LIBRARY DESTINATION lib/qt6/plugins/wayland-decoration-client)
    # La interfaz es privada: bc-session la usa solo con esta misma versión de Qt
    file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/qt-decoracion "${Qt6_VERSION}\n")
    install(FILES ${CMAKE_CURRENT_BINARY_DIR}/qt-decoracion DESTINATION lib/bc)
else()
    message(WARNING "Sin Qt6 WaylandClient privado (6.10 o posterior): las apps Qt de terceros llevarán el marco de Qt")
endif()

# Cuentas de internet: sincroniza el calendario y los recordatorios (sin ventanas; termina en cuanto acaba)
qt_add_executable(bc-cuentas src/cuentas_main.cpp src/mailmain.cpp src/mailsync.h src/mailsync.cpp src/mailstore.h src/mailstore.cpp src/db.h src/db.cpp src/imap.h src/imap.cpp src/mime.h src/mime.cpp src/calsync.h src/calsync.cpp src/contactsync.h src/contactsync.cpp src/syncutil.h src/vcard.h src/vcard.cpp src/davclient.h src/davclient.cpp src/keychain.h src/keychain.cpp src/agenda.h src/agenda.cpp src/ical.h src/ical.cpp src/icalmap.cpp)
target_link_libraries(bc-cuentas PRIVATE Qt6::Core Qt6::Gui Qt6::Network Qt6::DBus ${CMAKE_DL_LIBS})
install(TARGETS bc-cuentas RUNTIME DESTINATION lib/bc)
# Dictado: escucha y reconoce la voz sin internet (carga libvosk al arrancar; sin ella, avisa)
find_package(Threads REQUIRED)
add_executable(bc-dictado src/dictado_main.cpp)
target_link_libraries(bc-dictado PRIVATE Threads::Threads ${CMAKE_DL_LIBS})
install(TARGETS bc-dictado RUNTIME DESTINATION lib/bc)

# Terminal de BC (como el Terminal de macOS): solo si está QTermWidget (paquete «qtermwidget»)
find_package(qtermwidget6 QUIET)
if(qtermwidget6_FOUND)
    find_package(Qt6 REQUIRED COMPONENTS Widgets)
    add_executable(bc-terminal-app terminal/main.cpp)
    target_link_libraries(bc-terminal-app PRIVATE Qt6::Widgets qtermwidget6)
    install(TARGETS bc-terminal-app RUNTIME DESTINATION lib/bc)
    set(BC_TERMINAL_APP ON)
    install(FILES terminal/BC-Oscuro.colorscheme terminal/BC-Claro.colorscheme DESTINATION share/bc/terminal)
else()
    message(WARNING "qtermwidget6 no encontrado: no se compila la Terminal de BC (se usará Ghostty/Alacritty/foot)")
endif()

enable_testing()
set(BC_ENV "QT_QPA_PLATFORM=offscreen" "QT_QUICK_BACKEND=software")
add_test(NAME carga_es COMMAND bc-shell --check --lang es_ES --expect-title "Actualizaciones"
         --screenshot ${CMAKE_BINARY_DIR}/captura-es.png)
add_test(NAME carga_en COMMAND bc-shell --check --lang en --expect-title "Updates"
         --screenshot ${CMAKE_BINARY_DIR}/captura-en.png)
add_test(NAME movimiento_reducido COMMAND bc-shell --check --lang es_ES --reduced-motion
         --expect-title "Actualizaciones")
# Ningún texto nuevo sin traducir al inglés (shell/i18n/actualizar.py lo pone al día)
add_test(NAME copia_al_cerrar COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/copia-cerrar.sh $<TARGET_FILE:bc-shell>)
add_test(NAME apps_abren COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/abren.sh $<TARGET_FILE:bc-shell>)
add_test(NAME traduccion_completa COMMAND python3 ${CMAKE_CURRENT_SOURCE_DIR}/i18n/actualizar.py --comprobar)
add_test(NAME qml_qt_nuevo COMMAND python3 ${CMAKE_CURRENT_SOURCE_DIR}/tests/qml-nuevo.py)
set_tests_properties(carga_es carga_en movimiento_reducido PROPERTIES ENVIRONMENT "${BC_ENV}")

qt_add_executable(tst_shell tests/tst_shell.cpp src/globalmenu.h src/globalmenu.cpp src/applink.h src/applink.cpp src/polkitagent.h src/polkitagent.cpp src/audiotags.h src/audiotags.cpp src/imagelab.h src/imagelab.cpp src/tinynet.h src/tinynet.cpp src/weather.h src/weather.cpp src/installer.h src/installer.cpp src/sessionlist.h src/sessionlist.cpp src/sysmonitor.h src/sysmonitor.cpp src/clipboardhistory.h src/clipboardhistory.cpp src/updatechecker.h src/updatechecker.cpp src/launcher.h src/launcher.cpp src/espera.h src/espera.cpp src/filebrowser.h src/filebrowser.cpp src/filework.h src/filework.cpp
    src/systemstatus.h src/systemstatus.cpp src/sysbus.h src/sysbus.cpp src/pulse.h src/pulse.cpp src/appindex.h src/appindex.cpp src/packagestore.h src/packagestore.cpp src/swaycontrol.h src/swaycontrol.cpp src/pointer.h src/pointer.cpp src/proc.h src/userlist.h src/userlist.cpp src/greetd.h src/greetd.cpp src/powercontrol.h src/powercontrol.cpp src/telon.h src/telon.cpp src/appsettings.h src/appsettings.cpp src/fileindex.h src/fileindex.cpp src/desktopdata.h src/desktopdata.cpp)
target_link_libraries(tst_shell PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Network Qt6::DBus Qt6::Test)
target_compile_definitions(tst_shell PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
add_test(NAME modelo_archivos_y_lanzador COMMAND tst_shell)
set_tests_properties(modelo_archivos_y_lanzador PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
add_test(NAME apps_de_serie COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/apps_serie.sh ${CMAKE_CURRENT_SOURCE_DIR}/../build/overlay/usr/lib/bc/bc-apps-serie)
if(BC_TERMINAL_APP)
    add_test(NAME terminal_con_programa COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/terminal.sh $<TARGET_FILE:bc-terminal-app>)
endif()
add_test(NAME publicar_version_entera COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/publicar.sh ${CMAKE_CURRENT_SOURCE_DIR}/../build/publicar.sh)
add_test(NAME se_ejecutan_todas COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/todas.sh ${CMAKE_BINARY_DIR} ${CMAKE_CURRENT_SOURCE_DIR}/tests)
add_test(NAME base_de_otro_servidor COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/base.sh ${CMAKE_CURRENT_SOURCE_DIR}/../build/lib/rootfs.sh)
add_test(NAME montajes_al_compilar COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/montajes.sh ${CMAKE_CURRENT_SOURCE_DIR}/../build/lib/chroot.sh)
set_tests_properties(montajes_al_compilar PROPERTIES SKIP_RETURN_CODE 77)
find_program(XVFB_RUN xvfb-run)
if(TARGET bc-esquinas AND XVFB_RUN)
    add_executable(tst_gtk tests/tst_gtk.c)
    target_link_libraries(tst_gtk PRIVATE PkgConfig::GTK3)
    add_test(NAME barra_gtk COMMAND ${XVFB_RUN} -a $<TARGET_FILE:tst_gtk> $<TARGET_FILE:bc-esquinas>)
    set_tests_properties(barra_gtk PROPERTIES SKIP_RETURN_CODE 77)
endif()
add_test(NAME esquinas_antes_que_menus COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/esquinas.sh ${CMAKE_CURRENT_SOURCE_DIR}/esquinas/bc-esquinas.c)
add_test(NAME sesion_sin_volver_al_login COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/sesion.sh ${CMAKE_CURRENT_SOURCE_DIR}/../build/overlay/usr/bin/bc-session)
add_test(NAME greeter_login_ok COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/greeter_protocol.sh
         $<TARGET_FILE:bc-greeter> ${CMAKE_CURRENT_SOURCE_DIR}/tests/fake_greetd.py bc:bcos 0)
add_test(NAME greeter_login_clave_mala COMMAND ${CMAKE_CURRENT_SOURCE_DIR}/tests/greeter_protocol.sh
         $<TARGET_FILE:bc-greeter> ${CMAKE_CURRENT_SOURCE_DIR}/tests/fake_greetd.py bc:mala 10)
add_test(NAME greeter_captura COMMAND bc-greeter --check --size 1280x800 --lang es_ES
         --screenshot ${CMAKE_BINARY_DIR}/captura-greeter.png)
set_tests_properties(greeter_captura PROPERTIES ENVIRONMENT "${BC_ENV}")
pkg_check_modules(WLSERVER QUIET IMPORTED_TARGET wayland-server)
if(TARGET PkgConfig::WLCLIENT AND TARGET PkgConfig::WLSERVER)
    qt_add_executable(tst_noche tests/tst_noche.cpp src/nightlight.h src/nightlight.cpp)
    target_link_libraries(tst_noche PRIVATE Qt6::Core Qt6::Test PkgConfig::WLCLIENT PkgConfig::WLSERVER)
    target_compile_definitions(tst_noche PRIVATE BC_HAVE_GAMMA)
    add_test(NAME turno_de_noche COMMAND tst_noche)
endif()
qt_add_executable(tst_render tests/tst_render.cpp)
target_link_libraries(tst_render PRIVATE bcrender Qt6::Test)
add_test(NAME motor_render COMMAND tst_render)
qt_add_executable(tst_bordes tests/tst_bordes.cpp src/roundview.h src/roundview.cpp src/shadowframe.h src/shadowframe.cpp)
target_link_libraries(tst_bordes PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Test)
target_compile_definitions(tst_bordes PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
add_test(NAME bordes_limpios COMMAND tst_bordes)
qt_add_executable(tst_cristal tests/tst_cristal.cpp src/glassprovider.h src/glassprovider.cpp src/telon.h src/telon.cpp)
target_link_libraries(tst_cristal PRIVATE bcrender Qt6::Core Qt6::Gui Qt6::Quick Qt6::Test)
add_test(NAME cristal_columna COMMAND tst_cristal)
qt_add_executable(tst_asistente tests/tst_asistente.cpp)
target_link_libraries(tst_asistente PRIVATE Qt6::Core Qt6::Qml Qt6::Test)
target_compile_definitions(tst_asistente PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
add_test(NAME asistente COMMAND tst_asistente)
qt_add_executable(tst_envio tests/tst_envio.cpp src/nearbyshare.h src/nearbyshare.cpp)
target_link_libraries(tst_envio PRIVATE Qt6::Core Qt6::Network Qt6::Test)
add_test(NAME envio_cercano COMMAND tst_envio)
qt_add_executable(tst_musica tests/tst_musica.cpp src/audiotags.h src/audiotags.cpp)
target_link_libraries(tst_musica PRIVATE Qt6::Core Qt6::Test)
add_test(NAME etiquetas_de_musica COMMAND tst_musica)
qt_add_executable(tst_notas tests/tst_notas.cpp src/richedit.h src/richedit.cpp)
target_link_libraries(tst_notas PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Test)
add_test(NAME titulo_de_las_notas COMMAND tst_notas)
qt_add_executable(tst_red tests/tst_red.cpp src/pointer.h src/pointer.cpp src/proc.h src/ipp.h src/ipp.cpp src/printers.h src/printers.cpp src/vpn.h src/vpn.cpp src/firewall.h src/firewall.cpp src/sysbus.h src/sysbus.cpp)
target_link_libraries(tst_red PRIVATE Qt6::Core Qt6::Gui Qt6::Network Qt6::DBus Qt6::Test)
target_compile_definitions(tst_red PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
add_test(NAME impresoras_vpn_cortafuegos COMMAND tst_red)
qt_add_executable(tst_fotos tests/tst_fotos.cpp src/photos.h src/photos.cpp src/photoedit.h src/photoedit.cpp src/imagelab.h src/imagelab.cpp src/tinynet.h src/tinynet.cpp src/miniprovider.h src/miniprovider.cpp src/iconshape.h src/iconshape.cpp)
target_link_libraries(tst_fotos PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Test)
target_compile_definitions(tst_fotos PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
add_test(NAME fotos COMMAND tst_fotos)
qt_add_executable(tst_copias tests/tst_copias.cpp src/backup.h src/backup.cpp src/volumes.h src/volumes.cpp src/sysbus.h src/sysbus.cpp src/proc.h src/filebrowser.h src/filebrowser.cpp src/filework.h src/filework.cpp src/bclocale.h src/imagelab.h src/imagelab.cpp src/tinynet.h src/tinynet.cpp src/keychain.h src/keychain.cpp)
target_link_libraries(tst_copias PRIVATE Qt6::Core Qt6::Gui Qt6::DBus Qt6::Network Qt6::Test Qt6::Qml)
target_compile_definitions(tst_copias PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
qt_add_executable(tst_cuentas tests/tst_cuentas.cpp src/calsync.h src/calsync.cpp src/contactsync.h src/contactsync.cpp src/syncutil.h src/vcard.h src/vcard.cpp src/davclient.h src/davclient.cpp src/keychain.h src/keychain.cpp src/agenda.h src/agenda.cpp src/ical.h src/ical.cpp src/icalmap.cpp)
target_link_libraries(tst_cuentas PRIVATE Qt6::Core Qt6::Gui Qt6::Network Qt6::DBus Qt6::Test)
target_compile_definitions(tst_cuentas PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
qt_add_executable(tst_uso tests/tst_uso.cpp src/usage.h src/usage.cpp)
target_link_libraries(tst_uso PRIVATE Qt6::Core Qt6::Network Qt6::Test)
add_test(NAME uso COMMAND tst_uso)
qt_add_executable(tst_dictado tests/tst_dictado.cpp src/speechtext.h src/speechtext.cpp src/dictation.h src/dictation.cpp src/bclocale.h)
target_link_libraries(tst_dictado PRIVATE Qt6::Core Qt6::Network Qt6::Test ${CMAKE_DL_LIBS})
add_dependencies(tst_dictado bc-dictado)
add_test(NAME dictado COMMAND tst_dictado)
add_test(NAME calendario_y_cuentas COMMAND tst_cuentas)
qt_add_executable(tst_contactos tests/tst_contactos.cpp src/contacts.h src/contacts.cpp src/calsync.h src/calsync.cpp src/contactsync.h src/contactsync.cpp src/syncutil.h src/vcard.h src/vcard.cpp src/davclient.h src/davclient.cpp src/keychain.h src/keychain.cpp src/agenda.h src/agenda.cpp src/ical.h src/ical.cpp src/icalmap.cpp)
target_link_libraries(tst_contactos PRIVATE Qt6::Core Qt6::Gui Qt6::Network Qt6::DBus Qt6::Test)
target_compile_definitions(tst_contactos PRIVATE BC_SRC="${CMAKE_CURRENT_SOURCE_DIR}")
add_test(NAME contactos COMMAND tst_contactos)
qt_add_executable(tst_claves tests/tst_claves.cpp src/passwords.h src/passwords.cpp src/otp.h src/otp.cpp src/qrcode.h src/qrcode.cpp src/firefoxdata.h src/firefoxdata.cpp src/keychain.h src/keychain.cpp src/pamauth.h src/pamauth.cpp)
target_link_libraries(tst_claves PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Network Qt6::DBus Qt6::Test ${PAM_LIBRARY} ${CMAKE_DL_LIBS})
add_test(NAME contrasenas COMMAND tst_claves)
qt_add_executable(tst_camara tests/tst_camara.cpp src/camera.h src/camera.cpp src/camfx.h src/camfx.cpp src/photoedit.h src/photoedit.cpp src/imagelab.h src/imagelab.cpp src/tinynet.h src/tinynet.cpp)
target_link_libraries(tst_camara PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Test ${CMAKE_DL_LIBS})
add_test(NAME camara COMMAND tst_camara)
# Mensajes con formato (Correo): litehtml va en un módulo aparte, que solo se carga al abrir el primero
find_package(litehtml CONFIG QUIET)
if(litehtml_FOUND)
    qt_add_library(bc-html MODULE src/html/lite.cpp src/html/page.h)
    set_target_properties(bc-html PROPERTIES PREFIX "" OUTPUT_NAME bc-html CXX_STANDARD 20 AUTOMOC OFF)
    target_link_libraries(bc-html PRIVATE Qt6::Core Qt6::Gui litehtml)
    find_path(LITEHTML_INC litehtml/html.h)
    target_include_directories(bc-html SYSTEM PRIVATE ${LITEHTML_INC})
    target_link_options(bc-html PRIVATE -Wl,--no-undefined)
    install(TARGETS bc-html LIBRARY DESTINATION lib/bc)
else()
    message(WARNING "litehtml no encontrado: Correo enseñará los mensajes con el formato básico de Qt")
endif()
qt_add_executable(tst_html tests/tst_html.cpp src/html/page.h src/htmlview.h src/htmlview.cpp)
target_link_libraries(tst_html PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Network Qt6::Test)
add_test(NAME html COMMAND tst_html)

# Correo: mensajes MIME, IMAP y SMTP (contra un servidor de juguete), base local, conversaciones y búsqueda
qt_add_executable(tst_correo tests/tst_correo.cpp src/mailsync.h src/mailsync.cpp src/mailstore.h src/mailstore.cpp src/db.h src/db.cpp src/imap.h src/imap.cpp src/mime.h src/mime.cpp)
target_link_libraries(tst_correo PRIVATE Qt6::Core Qt6::Network Qt6::Test ${CMAKE_DL_LIBS})
add_test(NAME correo COMMAND tst_correo)
qt_add_executable(tst_portal tests/tst_portal.cpp src/portal.h src/portal.cpp)
target_link_libraries(tst_portal PRIVATE Qt6::Core Qt6::DBus Qt6::Test)
add_test(NAME portal_archivos COMMAND tst_portal)
qt_add_executable(tst_mpris tests/tst_mpris.cpp src/mpris.h src/mpris.cpp src/applink.h src/applink.cpp src/polkitagent.h src/polkitagent.cpp src/audiotags.h src/audiotags.cpp src/imagelab.h src/imagelab.cpp src/tinynet.h src/tinynet.cpp src/weather.h src/weather.cpp src/installer.h src/installer.cpp src/sessionlist.h src/sessionlist.cpp src/sysmonitor.h src/sysmonitor.cpp src/clipboardhistory.h src/clipboardhistory.cpp src/updatechecker.h src/updatechecker.cpp src/launcher.h src/launcher.cpp src/espera.h src/espera.cpp src/filebrowser.h src/filebrowser.cpp src/filework.h src/filework.cpp
    src/systemstatus.h src/systemstatus.cpp src/sysbus.h src/sysbus.cpp src/pulse.h src/pulse.cpp src/appindex.h src/appindex.cpp src/packagestore.h src/packagestore.cpp src/swaycontrol.h src/swaycontrol.cpp src/pointer.h src/pointer.cpp src/proc.h src/userlist.h src/userlist.cpp src/greetd.h src/greetd.cpp src/powercontrol.h src/powercontrol.cpp src/telon.h src/telon.cpp src/appsettings.h src/appsettings.cpp src/fileindex.h src/fileindex.cpp src/desktopdata.h src/desktopdata.cpp)
target_link_libraries(tst_mpris PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Network Qt6::DBus Qt6::Test)
# Estado por avisos (red, Bluetooth, reproductores) contra servicios simulados en un bus privado
qt_add_executable(tst_vivo tests/tst_vivo.cpp src/sysbus.h src/sysbus.cpp src/volumes.h src/volumes.cpp src/espera.h src/espera.cpp src/miniprovider.h src/miniprovider.cpp src/iconshape.cpp src/keychain.h src/keychain.cpp)
target_link_libraries(tst_vivo PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Network Qt6::DBus Qt6::Test)
# Las órdenes y las ventanas, con las apps de verdad en marcha
qt_add_executable(tst_ventanas tests/tst_ventanas.cpp src/applink.h src/applink.cpp src/shellcontrol.h src/shellcontrol.cpp)
target_link_libraries(tst_ventanas PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::DBus Qt6::Test)
find_program(BC_DBUS_RUN dbus-run-session)
if(BC_DBUS_RUN)
    add_test(NAME ventanas COMMAND ${BC_DBUS_RUN} -- $<TARGET_FILE:tst_ventanas>)
    set_tests_properties(ventanas PROPERTIES ENVIRONMENT "BC_SHELL=$<TARGET_FILE:bc-shell>")
    add_test(NAME copias COMMAND ${BC_DBUS_RUN} -- $<TARGET_FILE:tst_copias>)
    add_test(NAME estado_por_avisos COMMAND ${BC_DBUS_RUN} -- $<TARGET_FILE:tst_vivo>)
    # Música anunciada en el bus (MPRIS), con un mpv de mentira
    add_test(NAME musica_en_el_bus COMMAND ${BC_DBUS_RUN} -- $<TARGET_FILE:tst_mpris>)
    set_tests_properties(musica_en_el_bus PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
endif()

qt_add_executable(tst_notif tests/tst_notif.cpp src/notifications.h src/notifications.cpp)
target_link_libraries(tst_notif PRIVATE Qt6::Core Qt6::Gui Qt6::DBus Qt6::Test)
find_program(BC_DBUS_RUN_SESSION dbus-run-session)
if(BC_DBUS_RUN_SESSION)
    add_test(NAME notificaciones_dbus COMMAND ${BC_DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_notif>)
else()
    add_test(NAME notificaciones_dbus COMMAND tst_notif)
endif()
set_tests_properties(notificaciones_dbus PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
foreach(sz 1280x800 1920x1080 1024x640)
    add_test(NAME responsive_${sz} COMMAND bc-shell --check --lang es_ES --size ${sz}
             --expect-title "Actualizaciones" --screenshot ${CMAKE_BINARY_DIR}/captura-${sz}.png)
    set_tests_properties(responsive_${sz} PROPERTIES ENVIRONMENT "${BC_ENV}")
endforeach()
