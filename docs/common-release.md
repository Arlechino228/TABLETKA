> Historical build notes. For native Windows packages use [the current instructions](../README.md#build-and-run-with-msvc).

# Pregătirea release-ului comun 1.2.0-dev.3

Versiunea `1.2.0-dev.3` este mai nouă decât `1.2.0-dev.2` pe canalul
Development. Buildul Windows se face din `develop-windows`, iar buildul
Linux din snapshotul `13235b31e0f5b74e50456cdfc9cf81d65ccac32c` de pe
`origin/main`. Pachetele se validează separat înainte de pregătirea
manifestului comun. Etapa de pregătire se termină cu fișiere nesemnate.

## Windows x64

Din shell-ul Visual Studio x64, cu Ninja, Craft și Inno Setup instalate:

```powershell
$version = '1.2.0-dev.3'
$output = "dist/windows/$version"
./packaging/windows/build.ps1 -CraftRoot ./build/craft -InnoCompiler ./build/inno/ISCC.exe -Version $version -OutputDirectory $output
python ./packaging/prepare-update-manifest.py --version $version --windows-dir $output --notes 'TABLETKA 1.2.0-dev.3' --output "$output/TABLETKA-update-windows.json"
```

Scriptul de build rulează CTest și pornește pachetul înainte de ambalare.
Cheia publică oficială se citește implicit din `data/update-public-key.hex`.
Workflow-ul Windows pregătește aceleași fișiere ca artefacte CI.

## Manjaro x86_64 cu Plasma 6

Într-un checkout sincronizat cu GitHub, pe sistemul Manjaro țintă:

```bash
set -e
git fetch origin
git worktree add --detach ../TABLETKA-linux-dev3 13235b31e0f5b74e50456cdfc9cf81d65ccac32c
public_key=$(git show origin/develop-windows:data/update-public-key.hex)
version=1.2.0-dev.3
cd ../TABLETKA-linux-dev3
cmake -S . -B build/dev3 -G Ninja -DCMAKE_BUILD_TYPE=Release \
  "-DTABLETKA_VERSION=$version" "-DTABLETKA_UPDATE_PUBLIC_KEY=$public_key"
cmake --build build/dev3 --parallel 4
dbus-run-session -- env QT_QPA_PLATFORM=offscreen ctest --test-dir build/dev3 --output-on-failure --no-tests=error
python3 scripts/package-linux-update.py build/dev3 build/dev3/linux-update --notes "TABLETKA $version"
bash scripts/package-linux-desktop.sh build/dev3 build/dev3/linux-desktop
```

Se păstrează ABI-ul `manjaro-plasma6-v1` și epoch-ul de setări 1.
Pachetul Desktop servește instalării inițiale. Arhiva
`TABLETKA-Linux-x86_64.tar.gz` este fișierul de actualizare. Pe referința
Linux, `cpp_poweractions` a avut anterior un eșec raportat. Comenzile
de mai sus opresc pregătirea dacă CTest eșuează.

## Manifestul comun

Copiază arhiva de update Linux și manifestul ei în
`dist/windows/1.2.0-dev.3/linux/` din checkout-ul Windows. Generează
manifestul comun după ce ai în director și cele două pachete Windows
construite pentru aceeași versiune.

```powershell
$version = '1.2.0-dev.3'
$output = "dist/windows/$version"
python ./packaging/prepare-update-manifest.py --version $version --windows-dir $output --linux-manifest "$output/linux/TABLETKA-update.json" --notes 'TABLETKA 1.2.0-dev.3' --output "$output/TABLETKA-update.json"
```

Manifestul schema 1 include canalul `development`, SHA-256, dimensiunea,
platforma, arhitectura și URL-ul fiecărui asset. Tipurile sunt `inno`,
`portable` și `local-desktop`. Generatorul verifică hashul, ABI-ul și
versiunea arhivei Linux înainte să includă metadatele ei.

După aprobarea separată a release-ului, persoana autorizată va semna exact
octeții manifestului final folosind cheia oficială existentă în mediul
protejat de semnare. Fișierele care se publică împreună sunt cele trei
asseturi, `TABLETKA-update.json` și `TABLETKA-update.sig`.
