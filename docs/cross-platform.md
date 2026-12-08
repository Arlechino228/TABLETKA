# TABLETKA multiplatformă

## Inventar verificat

Referința Linux este main la 08ac0e8 și release-ul v1.2.0-dev.2, compilat
cu TABLETKA_VERSION=1.2.0-dev.2. CMake păstrează 0.0.0-dev.0 pentru buildurile
sursă fără versiune explicită. Snapshotul public origin/develop-windows este
fcb8d0f și declară 1.1.0-dev.2. Comparația folosește snapshotul public citit
separat, deoarece referința locală Windows este mai veche.

Înaintea modificărilor locale, 62 de fișiere QML/JS cu căi comune erau identice.
Cele cinci diferențe erau Main, Island, HomePanel, SettingsWindow și MusicPlayer.
Linux avea șase surse QML/JS pentru Search, Smart Behavior și Update Center
care lipseau în Windows. Windows avea două adaptoare QML pentru media și sunet.
În src, 44 de căi comune erau identice și 10 difereau. Updaterele se află la
căi diferite, astfel încât totalurile după cale nu măsoară duplicarea logică.

| Zonă | Linux | Windows la fcb8d0f | Portare |
| --- | --- | --- | --- |
| Insulă, ceas, dashboard | Referința vizuală și funcțională | Componente comune, cu diferențe în integrarea ferestrei și a playerului | Adoptă QML-ul Linux și păstrează adaptoarele cerute de Windows |
| Personaje, vreme, animații | Personaje, efecte și vreme | Componentele de bază sunt prezente | Verifică randarea, DPI, blurul și tranzițiile |
| Smart Behavior / Adaptive Position | Cinci moduri, geometrie KWin și protecție fullscreen | Fereastră Win32, regiune de input, tray și monitor selectabil, fără politica Smart Behavior | Refolosește smartbehavior.js cu evenimente Win32 și capabilități |
| Launcher de aplicații / Universal Search | KService, KIO și Baloo, favorite, recents și calculator | Căutare în Settings și geocodare pentru vreme, fără Universal Search | Refolosește scorarea, expresiile și istoricul. Înlocuiește enumerarea, indexarea și lansarea |
| Acțiuni rapide / media | D-Bus, MPRIS, servicii KDE și PulseAudio | GSMTC, Core Audio, clipboard Qt, tray, planuri de alimentare și baterie. Adaptoare fără funcționalitate pentru Wi-Fi, Bluetooth și unele servicii de desktop | Păstrează serviciile native și expune disponibilitatea pe acțiune |
| Shortcut-uri / instanță unică | KGlobalAccel, D-Bus, Settings/Search și comenzi de launcher | Niciun RegisterHotKey sau broker de instanță unică identificat. Tray-ul are vizibilitate, monitor și Quit | Adaugă shortcut-uri și IPC Windows, cu aceleași acțiuni |
| Hardware Control | Controale Linux, cu backend privilegiat separat | HardwareControl::available() întoarce false. Planurile de alimentare sunt implementate separat | Activează senzori și controale OEM numai după detectare și testare |
| Update Center | UpdateCenter.qml, Qt Network și helper atomic pentru ~/.local | Panou Settings propriu, SemVer/Ed25519/SHA-256 și helper Inno/Portable. Validarea nativă rămâne necesară | Partajează UI, verificare și clientul de rețea, păstrează helperul Windows |
| Build și packaging | Qt/KDE Linux, LayerShellQt, D-Bus, KIO și Baloo opțional. CMake Desktop + CpuPolicy | CMake selectează sursele Win32/WinRT, PowerShell, Craft, ICO/RC, Inno Setup și ZIP | Joburi native separate și o versiune comună explicită |

## Arhitectură și adaptoare

- **Common Core** rămâne în src. Refolosește calendarul, notițele, istoricul și
  modelele de configurare. Următoarea extracție este scorarea, calculatorul
  și istoricul din SearchBackend, fără KService, KIO sau Baloo.
- **Common QML UI** rămâne în qml, inclusiv Main ca punct de compoziție.
  Adaptoarele expun obiectele, proprietățile și semnalele folosite deja de UI.
  Disponibilitatea serviciului și starea funcției sunt proprietăți distincte.
  Expune modurile disponibile, motivul indisponibilității și semnalele de
  schimbare. Un false pentru Wi-Fi oprit nu poate reprezenta lipsa adaptorului.
- **Backends native** păstrează intrările Linux și Windows. Pe Windows
  folosește SetWinEventHook, GetForegroundWindow, DwmGetWindowAttribute și
  GetMonitorInfo, cu normalizare DPI, pentru geometrie și work area. Testează
  regiunea HWND și readucerea inputului. Reserved Space necesită AppBar
  verificat pe mai multe monitoare. Marchează modul indisponibil dacă eșuează.
- **Search pe Windows** folosește folderele Start Menu și AppsFolder, AUMID,
  IShellItemImageFactory, ShellExecuteEx sau IApplicationActivationManager.
  Windows Search SystemIndex/OLE DB oferă căutare de fișiere, cu fallback Qt
  limitat și anulabil. Pentru Quick Actions folosește ms-settings și API-urile
  de sistem, cu aceleași confirmări și limite de permisiuni. Explorează WMI/CIM
  pentru telemetrie și API-uri OEM documentate pentru scriere hardware.
- **Update Core** este tabletka_update_core. **Update Client** este ținta
  tabletka_update_client, cu Qt Network, modelul QML și contractul UpdateTarget.
  Adaptorul Linux furnizează selecția, stagingul, istoricul și helperul local.
  Windows trebuie să le conecteze la helperul său și să păstreze verificarea
  și rollbackul native. Installerul, packaging-ul și testele au intrări proprii.
- **Single instance și shortcut-uri Windows** folosesc un broker per utilizator
  și sesiune, cu mutex Win32 și IPC local cu ACL de utilizator. RegisterHotKey
  și WM_HOTKEY raportează conflictele. Păstrează tray-ul nativ și testează
  transferul focusului și acțiunile Settings, Search, Toggle, Restart și Quit.

## Launchere

Linux păstrează launcherul KDE, tray, D-Bus și autostartul opțional din aplicație.
Generatorul scripts/package-linux-desktop.sh ambalează componenta CMake Desktop
separat de pachetul de update, reutilizând șablonul launcherului și SVG-ul
oficial. Utilizatorul extrage arhiva Desktop și rulează bash install.sh.
Git, CMake și instrumentele de build sunt necesare numai la ambalare. Bundle-ul
folosește bibliotecile și pluginurile locale din ghidul updaterului. Este pentru
Linux x86_64 din distribuția buildului, cu ~/.local și locația implicită XDG
pentru date. Refuză suprascrierea unei instalări existente. Dezinstalarea se face
cu ~/.local/bin/tabletka-desktop-uninstall --uninstall. Preferințele rămân în
profil. Bundle-ul nu conține helperul privilegiat CPU sau politici Polkit.

Comandă pentru ambalator, după un build Release configurat cu versiunea și cheia publică:

```bash
bash scripts/package-linux-desktop.sh build /tmp/tabletka-desktop
```

Arhiva de update și arhiva Desktop sunt artefacte distincte. Semnătura manifestului
updaterului autentifică numai asseturile din manifest. Pentru distribuția publică,
include hashul installerului Desktop în metadatele release-ului înainte de semnare.


Windows păstrează Inno Setup și Portable ZIP. Generează ICO din SVG-ul Linux.
Verifică Start Menu, opțiunea shortcut Desktop, autostart HKCU, tray, instanța
unică și accesul la Settings/Search. Livrează DLL-urile Qt/KDE, qwindows și
pluginurile QML, plus runtime-ul necesar conform licenței de distribuție.
Utilizatorul nu trebuie să instaleze Qt sau Visual Studio. Păstrează markerul și
registrul Inno. Portable pornește dintr-un director inscriptibil al utilizatorului.

## Actualizări și versiuni

Schema 1 are un tabel packages după numele assetului. Linux citește exclusiv
TABLETKA-Linux-x86_64.tar.gz și verifică platforma, arhitectura, distribuția/ABI,
tipul și epoch-ul setărilor. Windows selectează TABLETKA-Setup-x64.exe pentru Inno
sau TABLETKA-Portable-x64.zip pentru Portable. Snapshotul Windows verifică
semnătura manifestului și hashul assetului ales. Noul adaptor Windows trebuie
să valideze și metadatele declarate pentru platformă și tipul instalării.
Instalatorul Desktop Linux are un nume distinct și nu este ofertă de update.
Un manifest comun poate include ambele platforme fără schimbarea schemei.
Semnează JSON-ul final o singură dată cu cheia oficială existentă și compilează
aceeași cheie publică pe ambele platforme. Păstrează SHA-256, canalele, istoricul,
protecția la downgrade și rollbackul.

SemVer ordonează **1.2.0-beta.1 sub 1.2.0-dev.2**. Pentru actualizare directă
de la prerelease-ul distribuit, folosește o bază mai mare, de exemplu 1.2.1-beta.1,
după aprobarea parității. Altfel, 1.2.0-beta.1 necesită instalare separată.
Versiunea se fixează explicit pentru ambele builduri, manifest și tag.

## CI, sincronizare și verificare

1. Notează SHA-urile și aprobă matricea de capabilități. Folosește diff-uri
   selective pe fișiere comune, păstrând src/windows, media/sunet, resursele
   Inno și helperul nativ. Verifică individual cele cinci surse QML divergente.
2. Jobul Linux actual este manual și produce un artefact de încercare pe
   Arch. Pregătește un build Manjaro nativ pentru pachetele Manjaro, cu CTest
   și validare KDE Wayland. Generează separat pachetul update și Desktop.
3. Jobul Windows x64 existent folosește PowerShell/Craft și pregătește
   Setup/Portable. Rulează CTest nativ și probe pe Windows 10 și 11, inclusiv
   instalare fără SDK, tray, shortcut-uri, Search, Setup/Portable update,
   eșec la pornire și rollback. Buildurile Linux validează doar partea portabilă.
4. După aprobarea ambelor matrice, generează manifestul comun din artefacte
   verificate. Semnează în environment protejat cu review, apoi verifică
   asseturile publice. Workflow-ul Windows update-release.yml folosește încă
   pachetul Linux portabil vechi. Înlocuiește-l cu pachetul local-desktop
   validat înainte de release comun.
5. Păstrează ramurile până la decizie explicită. După paritatea nativă,
   evaluează un singur arbore sursă cu două builduri CMake, fără migrare
   automată și fără suprascrierea adaptoarelor native.

Pe Manjaro, cpp_poweractions are o problemă preexistentă cu 3 acțiuni
simulate din 5. Testul rămâne activ.
