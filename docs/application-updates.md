# TABLETKA application updates

**Settings → Updates** checks for TABLETKA releases. The existing Updates tab
continues to show Manjaro repository package updates.

## Supported installations

The in-app installer updates the user-owned `~/.local/bin/dynamic-island`
installed by CMake's `Desktop` component, with its companion
`~/.local/bin/tabletka-update-helper`. It requires Linux x86_64, a recent Linux
kernel with pidfds and an update package from the same supported distribution
family. Release compatibility also depends on the system libraries used to
build the binary. The current packages use the system Qt 6.8+ and KDE Frameworks 6,
KIO, KService, LayerShellQt, PulseAudio libraries, OpenSSL and libarchive.
Run under KDE Plasma 6 Wayland with the Qt Wayland and Kirigami QML plugins
installed. Baloo is optional when no Baloo library was found at build time.
An Arch build is not a Manjaro package. Even on the matching rolling
distribution, older system libraries can prevent startup.

System-wide builds and packages owned by pacman, dpkg or RPM remain managed
by their original installation method. The helper also checks those managers
before replacing a file. AppImage is not an installation target yet.
The updater replaces one executable. The helper, launcher, tray/autostart
configuration, user data and privileged CPU-policy resources remain at their
existing paths. If a release requires a new helper or privileged component,
update it through the original administrator-approved installation method.
No privileged component is included in the update archive.

```bash
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build-local --parallel 4
cmake --install build-local --component Desktop
"$HOME/.local/bin/dynamic-island" --settings
```

## Builds, packages and signing

`TABLETKA_VERSION` is the CMake build version for the app, UI and package
generator. Its default `0.0.0-dev.0` is an unversioned build sentinel. Use
`MAJOR.MINOR.PATCH`, `MAJOR.MINOR.PATCH-beta.N` or
`MAJOR.MINOR.PATCH-dev.N` for explicitly versioned builds. The compiled public
key is `TABLETKA_UPDATE_PUBLIC_KEY` (32 raw Ed25519 bytes, 64 hex digits).
A build without the key refuses to accept a release offer. Set a new
`TABLETKA_UPDATE_ABI` identifier for a breaking runtime dependency baseline.

Build on the target distribution, then run:

```bash
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release \
  "-DTABLETKA_VERSION=$RELEASE_VERSION" "-DTABLETKA_UPDATE_PUBLIC_KEY=$RELEASE_PUBLIC_KEY"
cmake --build build-local --parallel 4
python3 scripts/package-linux-update.py build-local /tmp/tabletka-dist --notes "Release notes"
```

The Python command writes an **unsigned** test archive and schema 1 manifest.
The signed Linux manifest uses the Windows schema's top-level version, notes,
and package table. It adds channel and per-asset platform, architecture, ABI,
settings epoch, package type and exact GitHub URL. The Windows branch's older
Linux portable archive is filtered out because it lacks the signed local
installation metadata. Only this package asset name is accepted.
The archive contains `TABLETKA/dynamic-island`, `TABLETKA/LICENSE` and
`TABLETKA/VERSION`. The latter two files are checked against the archive
allowlist and are never installed by the helper. The Linux limit is 256 MiB
unpacked and the metadata limit is 64 KiB.

For an approved official release, keep the signing key outside the repository
and binaries. Confirm the raw public key matches the compiled key. Sign the
exact manifest bytes using a trusted offline machine or a protected CI
environment such as `tabletka-release` with required reviewers:

```bash
openssl pkeyutl -sign -rawin -inkey "$RELEASE_PRIVATE_KEY_FILE" \
  -in /tmp/tabletka-dist/TABLETKA-update.json \
  -out /tmp/tabletka-dist/TABLETKA-update.sig
```

Once approved, the administrator can publish the archive, JSON and detached
signature together in the official repository under `v<version>`. A combined
Windows and Linux release must assemble the single manifest before signing it.
The existing Windows workflow also uses GitHub Releases and protected signing,
but its Linux packaging step needs to call the new package generator before it
can distribute local Linux updates. The local generator never creates tags,
signs automatically, uploads, or publishes. The manual **Build Linux update test
package** workflow builds on Arch, runs CTest, and only uploads a CI artifact.
Use a Manjaro environment for the Manjaro package.

## Transactions and limits

The Qt downloader checks GitHub over HTTPS, restricts redirects, remembers the
release ETag for the current process, verifies the manifest before accepting the
offer and checks the signed byte count and SHA-256 during download. The helper
independently repeats validation before extraction and has a lower-level
archive allowlist. It rejects links, duplicate entries and anything outside
the expected archive layout. There is no automatic installation.
An existing offer or interrupted transfer can be discarded or downloaded again.

The local transaction uses a private directory on the same filesystem as the
executable, a process lock, a recovery journal and an atomic rename.
After QML has loaded and the event loop runs, the new application acknowledges
startup. Startup failure restores the old executable. A subsequent launch
recovers a pending transaction. One prior executable is retained for explicit
rollback. The settings epoch contract only permits updates whose signed schema
matches this build. A change that needs an incompatible settings migration
requires a new installation path or a separately designed migration strategy.
Health acknowledgement checks initialization, not every device, plugin or
feature. The offer list currently uses the first 100 GitHub releases.

## Verification

Run the updater-specific tests and then the full suite:

```bash
ctest --test-dir build -R 'cpp_(updateverification|appupdater)' --output-on-failure
dbus-run-session -- ctest --test-dir build --output-on-failure
```

The updater tests cover SemVer, channel and asset selection, compatibility,
missing keys, Ed25519 and SHA-256, network errors, cancellation and truncation.
The pre-existing `cpp_poweractions` test detects three mock actions instead
of five in the Manjaro / Qt 6.12 test environment. It remains enabled.

For the isolated integration test, prepare a writable temporary fixture with
`old/dynamic-island` and `old/tabletka-update-helper` built as `0.0.0-dev.10`,
`new/dynamic-island` built as `0.0.0-dev.11`, and an `offer/` directory
holding the newer archive, manifest and signature. Build both versions with
the public half of a disposable test key. Keep the corresponding private
PEM as `signing-test.pem` inside the fixture, never in the repository. Run
`dbus-run-session -- python3 tests/update/test-linux-update.py "$FIXTURE"`.
The harness creates a separate home and XDG directories, validates installation
and rollback, and generates signed rejection cases. It uses no official credentials.

## Porting inventory

The Linux branch used no application SemVer before this change.
The historical tag `linux-stable-v1` is not SemVer. The checked-in local Windows
snapshot `daf5c94` had no application updater or CMake version. The public
`develop-windows` snapshot `fcb8d0f` declares **1.1.0-dev.2** and includes
Ed25519/SHA-256 verification, a SemVer parser, an updater page, Windows
Inno/portable installers, Windows and Linux package workflows and updater tests.
Those sources and workflows are implementation evidence, not proof of a
successful Windows update.

| Feature | Linux `main` | Public Windows snapshot | Porting step |
| --- | --- | --- | --- |
| Smart Behavior / Adaptive Position | KWin window state, LayerShellQt, click regions | Shared shell, without Linux's Smart Behavior policy | Share policy and QML, supply Win32 window/work-area detection and input-region implementation |
| App Launcher / Universal Search | KService, KIO, Baloo, Qt search and calculator | Linux search module absent | Share search ranking, parser, preferences and UI. Adapt Windows apps, file indexing and native launch |
| Shortcut and shell integration | KGlobalAccel, KDE tray, D-Bus | Win32 shell services and no equivalent global shortcuts in snapshot | Map existing actions to RegisterHotKey and validate focus and conflicts |
| QML, characters and effects | Shared island, newer Search and Smart Behavior settings | Shared characters and effects, a separate Updates page | Reconcile only the new QML bindings and test shape, animation and theme parity |
| Hardware Control | Linux sysfs / CPU policy and Polkit | Native power, media and audio services without OEM control parity | Define a capability interface and enable only supported hardware controls |
| Update Center | Qt Network, common verification and Linux local helper | Qt Network, Inno/portable helper, packaged drivers | Share release selection and trust code. Keep the Windows installer and implement its transport target and recovery adapter |

Tests for Windows need MSVC x64 builds, installer and portable fixtures,
startup acknowledgement, broken-update recovery, settings epoch handling,
and shortcut behavior on Windows 10 and 11. The Linux changes do not perform
a branch merge or change the Windows workflow.

## Local signing setup for 1.2.0 development builds

Run the following from the repository in a terminal to try the existing
encrypted key. The script reads its passphrase once without echo and passes it
to OpenSSL through file descriptors. On success it saves the
verified public PEM and raw hexadecimal key outside the repository.

```bash
bash scripts/initialize-signing-key.sh --recover
```

If the password is unavailable and the existing key is unused, run
`bash scripts/initialize-signing-key.sh` instead. It creates a new encrypted
Ed25519 key at `~/.config/tabletka-signing/tabletka-ed25519-private.pem`
and leaves the original `tabletka-private.pem` in place. Key generation asks for
the passphrase and its confirmation once. Both modes sign and
verify a probe before saving the public files. Existing output files are
never overwritten.

Build and install the initial version with the verified key:

```bash
TABLETKA_SIGNING_DIR="$HOME/.config/tabletka-signing"
TABLETKA_RELEASE_PUBLIC=$(cat "$TABLETKA_SIGNING_DIR/tabletka-ed25519-public.hex")
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DTABLETKA_VERSION=1.2.0-dev.1 \
  "-DTABLETKA_UPDATE_PUBLIC_KEY=$TABLETKA_RELEASE_PUBLIC"
cmake --build build-local --parallel 4
"$HOME/.local/bin/dynamic-island" --quit
cmake --install build-local --component Desktop
"$HOME/.local/bin/dynamic-island" --settings
```

Select **Development** in Update Center if an older preference was already
saved. Builds without a saved channel use the build version's channel.

Use the same public key for the candidate build. Choose a fresh local output
directory before packaging. Use the original private PEM path when recovery
succeeded.

```bash
TABLETKA_SIGN_KEY="$TABLETKA_SIGNING_DIR/tabletka-ed25519-private.pem"
TABLETKA_DIST=$(mktemp -d /tmp/tabletka-1.2.0-dev.2.XXXXXX)
cmake -S . -B build-local -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DTABLETKA_VERSION=1.2.0-dev.2 \
  "-DTABLETKA_UPDATE_PUBLIC_KEY=$TABLETKA_RELEASE_PUBLIC"
cmake --build build-local --parallel 4
python3 scripts/package-linux-update.py build-local "$TABLETKA_DIST" --notes "Development update 1.2.0-dev.2"
openssl pkeyutl -sign -rawin -inkey "$TABLETKA_SIGN_KEY" \
  -in "$TABLETKA_DIST/TABLETKA-update.json" -out "$TABLETKA_DIST/TABLETKA-update.sig"
openssl pkeyutl -verify -rawin -pubin -inkey "$TABLETKA_SIGNING_DIR/tabletka-ed25519-public.pem" \
  -in "$TABLETKA_DIST/TABLETKA-update.json" -sigfile "$TABLETKA_DIST/TABLETKA-update.sig"
```

Automatizarea compilării, semnării și publicării este documentată în [Release automation](release-automation.md).
