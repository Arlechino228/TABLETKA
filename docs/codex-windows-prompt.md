# Prompt pentru Codex pe Windows

Lucrează în copia TABLETKA Windows din repository-ul
https://github.com/Arlechino228/TABLETKA. Verifică starea locală și versiunile
reale ale develop-windows și origin/main prin operațiuni Git de citire.
Folosește raportul docs/cross-platform.md de pe main și Linux ca referință
vizuală. Confirmă că etapa de portare a fost autorizată. Până atunci fă
numai inventar. După autorizare, lucrează local pe develop-windows și
păstrează modificările utilizatorului. Nu face merge, commit, push, tag
sau release fără aprobare separată.

1. Compilează și testează baseline-ul Windows nativ x64 cu MSVC, Qt 6,
   CMake și uneltele folosite de packaging/windows/build.ps1. Raportează
   versiunile, configurația, erorile preexistente și rezultatele efective.
   Nu considera un build Linux drept validare Windows.
2. Păstrează Win32, WinRT GSMTC, Core Audio, tray, clipboard, alimentarea,
   autostartul HKCU și fluxurile Inno/Portable existente. Integrează selectiv
   QML-ul Linux pentru insulă, ceas, vreme, personaje, animații, aspect,
   dashboard, setări, Search, Hardware Control și Update Center. Fără
   redesenare sau dependențe KDE/Wayland în adaptoarele Windows.
3. Separă adaptoarele pentru ferestre, catalog, fișiere, shortcut-uri,
   media și hardware. Expune capabilitățile și motivele indisponibilității.
   Folosește hook-uri WinEvent, DWM și work area/DPI pe monitor. Aplică
   politica comună pentru toate cele cinci moduri Smart Behavior.
   Verifică Adaptive Position peste browser, AppBar pentru Reserved Space,
   click-through și revenirea la starea anterioară după Search.
4. Refolosește UI-ul și algoritmii pentru Universal Search, favorite,
   recents, fuzzy, calculator și quick actions. Adaptează catalogul prin
   Start Menu și AppsFolder/AUMID, lansarea prin shell sau activation
   manager, fișierele prin Windows Search și fallback Qt anulabil.
   Păstrează confirmările pentru acțiunile de alimentare. Folosește
   RegisterHotKey și broker per utilizator cu IPC restricționat. Leagă
   Settings, Search și acțiunile tray. Activează hardware numai dacă este
   detectat și testat.
5. Integrează tabletka_update_core, tabletka_update_client și Update Center
   comun printr-un adaptor Windows. Păstrează Ed25519, SHA-256, SemVer,
   canalele, istoricul și rollbackul. Alege Setup pentru Inno și ZIP
   pentru Portable, verificând markerul și registrul. Folosește aceeași
   cheie publică oficială Linux. Nu accesa sau genera chei private.
   Păstrează schema 1 compatibilă cu Linux 1.2.0-dev.2 prin asseturi separate.
   Testează manifest mixt, downgrade, semnătură invalidă, instalare
   întreruptă și restaurare.
6. Produce Setup.exe Inno și Portable ZIP pentru x64 cu ICO generat din
   SVG-ul Linux, Qt/KDE și runtime-urile necesare. Verifică lansarea fără
   Qt, SDK, Visual Studio, Git sau CMake preinstalate, Start Menu, shortcut
   Desktop opțional, autostart, dezinstalare și păstrarea datelor. Testează
   Windows 10 și 11 sau raportează exact sistemele disponibile.
7. Propune o versiune comună după paritate. 1.2.0-beta.1 este mai veche
   decât 1.2.0-dev.2 conform SemVer. Pentru update automat, propune
   1.2.1-beta.1 sau o bază mai mare și cere aprobarea. Verifică CTest și
   ambele launchere. Documentează rezultatele, capabilitățile lipsă și
   testele hardware. Nu publica sau semna un release comun în această etapă.

Prezintă rezultatele și impedimentele în limba română. Nu marca drept
funcționale componentele nevalidate.
