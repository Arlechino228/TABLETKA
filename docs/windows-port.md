> Historical build notes. For native Windows packages use [the current instructions](../README.md#build-and-run-with-msvc).

# Portarea TABLETKA pe Windows

Portarea a pornit de la `develop-windows` la `fcb8d0f`, cu `origin/main`
la `13235b3` ca referin??. Configura?ia versiunii comune
`1.2.0-dev.3` este descris? ?n [preg?tirea release-ului comun](common-release.md).
Pachetele acestei versiuni sunt preg?tite local pentru validare.

## Rulare din checkout

Din terminalul PowerShell din VS Code, rulează `.\run-dev.ps1`. Scriptul
inițializează MSVC x64, caută prefixul MSVC Qt/KDE în `build/craft` și în
variabilele de mediu, apoi configurează și compilează incremental în
`build/windows-x64`. Pentru un alt prefix, folosește
`.\run-dev.ps1 -Prefix C:\CraftRoot`. Prefixul trebuie să conțină Qt 6,
CalendarCore, Kirigami, IconThemes, OpenSSL și LibArchive.

Instanța de dezvoltare pornește cu un profil separat și cu acces hardware
doar pentru citire. Scriptul închide grațios instanța anterioară din același
director de compilare. Opțiunea `-Test` rulează CTest înainte de lansare,
`-SmokeTest` verifică randarea primului cadru și închide aplicația, iar
`-BuildOnly` compilează fără lansare. Jurnalele de pornire sunt în directorul
de compilare.

## Compilare și distribuție

Într-un shell Visual Studio x64, cu Qt și KDE instalate în prefixul Craft:

```powershell
./packaging/windows/build.ps1 -CraftRoot ./build/craft -InnoCompiler ./build/inno/ISCC.exe -Version 1.2.0-dev.3 -OutputDirectory dist/windows/1.2.0-dev.3
```

Scriptul rulează CTest, adună bibliotecile Qt/KDE, pluginurile și
runtime-ul redistribuibil MSVC. Înainte de ambalare lansează executabilul
cu PATH limitat la Windows și fără căi Qt de dezvoltare. Testele locale au
folosit Windows 11 Pro 26H2 build 26300.9278, MSVC 14.52.37025,
Windows SDK 10.0.26100.0, Qt 6.12.0, CMake 4.4.4, Ninja 1.13.2 și
Inno Setup 6.7.4. Baseline-ul a trecut 13 teste CTest, iar portarea 16.

| Artefact de referin?? `1.1.0-dev.2` din `dist/windows/port` | SHA-256 |
| --- | --- |
| `TABLETKA-Setup-x64.exe` | `42a5999917674d444e7422f24c80fb9560dff0cdef9165aff931bc70d2854c69` |
| `TABLETKA-Portable-x64.zip` | `72d28c7a5520b998f314ba501404445f2def871b28dcf29f23295870b0438daa` |

Installerul și arhiva pornesc prin `TABLETKA.exe`. Launcherul poate
transmite instanței din sesiunea curentă comenzile `--search`, `--settings`,
`--smart`, `--toggle`, `--restart` și `--quit`. Search este disponibil
și în tray. Scurtătura globală implicită este Ctrl+Alt+Space. În cazul
unui conflict la înregistrare, interfața afișează indisponibilitatea.

## Actualizări

`data/update-public-key.hex` conține cheia publică integrată în executabilul
Linux `v1.2.0-dev.2`, verificată cu semnătura manifestului publicat. Pentru
schema 1 mixtă, intrările Windows folosesc `platform: windows`,
`architecture: x86_64` și tipul `inno` sau `portable`. Pachetele Windows
mai vechi rămân compatibile cu intrările de schemă 1 care conțin doar
dimensiunea și hashul. Adaptorul verifică markerul local și registrul
instalatorului pentru a selecta pachetul.

Au fost verificate pornirea ambelor pachete, scurtăturile Start Menu și
Desktop, autostartul HKCU și dezinstalarea. Cu pachete de test semnate
anterior, helperul a verificat instalarea și revenirea după eșecul probei
de pornire atât pentru Portable, cât și pentru Inno. Pentru Inno s-a
verificat și restaurarea versiunii din registru. Testele Portable au
respins o semnătură modificată, un pachet modificat și un downgrade.

Pentru `1.2.0-dev.3`, CTest a trecut toate cele 16 teste. Pachetul
Portable a pornit și a trecut verificarea de integritate ZIP. Inno a
produs executabilul cu versiunea `1.2.0-dev.3`. Reinstalarea acestei
versiuni a fost omisă pentru a păstra instalarea sau intrarea de
autostart existentă. Testele complete de instalare rămân cele rulate pe
buildul anterior, cu aceeași configurație Inno.

Pe monitorul disponibil, la scalare de 125%, proba Win32 a confirmat
rezervarea și eliberarea a 45 px fizici prin AppBar, regiunea nativă
și comutarea stilului `WS_EX_TRANSPARENT`. Search a extins regiunea
insulei la deschidere și a restaurat-o la închidere.

## Validare rămasă

Windows 10 și o instalare Windows 11 curată, fără instrumente de
dezvoltare instalate, rămân de testat. Mai trebuie validate vizual
Adaptive Position peste browsere, Reserved Space pe mai multe monitoare,
click-through între procese și scenariile cu DPI mixt. Backendurile
Windows Search și AppsFolder folosesc Shell, cu o căutare limitată în
directoare drept rezervă pentru fișiere. Pentru telemetria ASUS, diagnosticare și setările Windows de alimentare,
vezi [suportul hardware Windows](windows-hardware.md).
Revenirea automată după eșecul pornirii este disponibilă, iar restaurarea
manuală din Update Center și recuperarea după oprirea forțată a helperului
în mijlocul tranzacției rămân de implementat.
