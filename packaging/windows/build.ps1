param(
    [Parameter(Mandatory)][string]$CraftRoot,
    [Parameter(Mandatory)][string]$InnoCompiler,
    [string]$Version = '1.2.0-dev.6',
    [string]$UpdatePublicKey,
    [string]$OutputDirectory = 'dist/windows'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
if (-not $PSBoundParameters.ContainsKey('UpdatePublicKey')) {
    $UpdatePublicKey = (Get-Content -Raw -LiteralPath "$root/data/update-public-key.hex").Trim()
}
$CraftRoot = (Resolve-Path $CraftRoot).Path
$InnoCompiler = (Resolve-Path $InnoCompiler).Path

function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program exited with code $LASTEXITCODE" }
}

if ($env:VSCMD_ARG_TGT_ARCH -ne 'x64' -or -not $env:WindowsSDKVersion) {
    throw 'Run this script from an x64 Visual Studio developer shell with a Windows SDK.'
}
$compiler = (Get-Command cl.exe -CommandType Application).Source
# CMake and Ninja must agree on the MSVC dependency output prefix.
$env:VSLANG = '1033'

$qtBin = Join-Path $CraftRoot bin
$env:PATH = "$qtBin;$CraftRoot\dev-utils\bin;$env:PATH"
$qtpaths = Get-ChildItem -LiteralPath $qtBin -Filter 'qtpaths*.exe' | Select-Object -First 1
if (-not $qtpaths) { throw 'Qt qtpaths could not be found in the Craft prefix.' }
$qml = Invoke-Checked $qtpaths.FullName @('--query', 'QT_INSTALL_QML')
$plugins = Invoke-Checked $qtpaths.FullName @('--query', 'QT_INSTALL_PLUGINS')
$kdeQml = Join-Path $qml 'org/kde'
if (-not (Test-Path "$kdeQml/kirigami/qmldir")) { throw "Kirigami QML is missing from $qml" }
$env:QML_IMPORT_PATH = $qml

$build = Join-Path $root 'build/windows-x64'
Invoke-Checked cmake @('-S', $root, '-B', $build, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
    "-DCMAKE_CXX_COMPILER=$compiler", "-DCMAKE_PREFIX_PATH=$CraftRoot",
    "-DTABLETKA_VERSION=$Version", "-DTABLETKA_UPDATE_PUBLIC_KEY=$UpdatePublicKey")
Invoke-Checked cmake @('--build', $build, '--parallel', '4')
Invoke-Checked ctest @('--test-dir', $build, '--output-on-failure', '--no-tests=error')

# Use a fresh staging directory so removed plugins cannot leak from earlier builds.
$staging = Join-Path $build ([guid]::NewGuid().ToString())
$payload = Join-Path $staging TABLETKA
$scan = Join-Path $staging qml-scan
New-Item -ItemType Directory -Path $payload, $scan | Out-Null
$exe = Join-Path $payload 'TABLETKA.exe'
Copy-Item "$build/native/TABLETKA.exe" $exe
Copy-Item "$root/native/assets/LICENSE.txt" "$payload/ASSET-LICENSE.txt"
Copy-Item "$build/tabletka-update-helper.exe" $payload
Copy-Item "$root/LICENSE" $payload
Set-Content -Encoding Ascii "$payload/tabletka.portable" 'TABLETKA'

# Ship the redistributable runtime app-locally so Portable also works on a clean system.
$crt = Get-ChildItem (Join-Path $env:VCToolsRedistDir 'x64') -Directory -Filter 'Microsoft.VC*.CRT' |
    Select-Object -First 1
if (-not $crt) { throw 'The redistributable x64 MSVC runtime directory is missing.' }
Copy-Item "$($crt.FullName)/*.dll" $payload

# Give windeployqt the Windows QML tree without the Plasma media and mixer modules.
Get-ChildItem "$root/qml" -File |
    Where-Object Name -NotIn @('MprisPlayers.qml', 'SoundSource.qml') |
    Copy-Item -Destination $scan
Copy-Item "$root/qml/windows/*.qml" $scan
Copy-Item "$root/native/qml" "$scan/native" -Recurse
Invoke-Checked "$qtBin/windeployqt.exe" @(
    '--release', '--no-compiler-runtime', '--plugindir', $payload,
    '--include-plugins', 'qico,qjpeg,qsvg,qsvgicon,qschannelbackend',
    '--exclude-plugins', 'qopensslbackend',
    '--qmldir', $scan, '--qmlimport', $qml, $exe
)

# Qt deployment scans Qt plugins. Ship the KDE QML tree and resolve native imports
# of the application and all staged plugins against the same Craft prefix.
New-Item -ItemType Directory -Force "$payload/qml/org" | Out-Null
Copy-Item $kdeQml "$payload/qml/org" -Recurse -Force
$iconEngine = Join-Path $plugins 'kiconthemes6'
if (-not (Test-Path $iconEngine)) { throw 'The KDE icon engine is missing from the Craft prefix.' }
Copy-Item $iconEngine $payload -Recurse

@'
[Paths]
Prefix=.
Plugins=.
QmlImports=qml
'@ | Set-Content -Encoding Ascii "$payload/qt.conf"

# qwindows must match the layout declared in qt.conf.
if (-not (Test-Path "$payload/platforms/qwindows.dll")) { throw 'Qt Windows platform plugin was not deployed.' }
$queue = New-Object 'System.Collections.Generic.Queue[string]'
Get-ChildItem $payload -Recurse -File | Where-Object Extension -In '.dll', '.exe' |
    ForEach-Object { $queue.Enqueue($_.FullName) }
while ($queue.Count) {
    $binary = $queue.Dequeue()
    $imports = Invoke-Checked dumpbin @('/nologo', '/dependents', $binary)
    foreach ($line in $imports) {
        if ($line -notmatch '^\s+([\w.+-]+\.dll)\s*$') { continue }
        $dll = $Matches[1]
        if ($dll -match '^(api|ext)-ms-win-' -or (Test-Path "$payload/$dll")) { continue }
        if (Test-Path "$qtBin/$dll") {
            Copy-Item "$qtBin/$dll" $payload
            $queue.Enqueue((Join-Path $payload $dll))
        } elseif (-not (Test-Path "$env:SystemRoot/System32/$dll")) {
            throw "$binary imports $dll, which is absent from both Craft and Windows."
        }
    }
}

# Verify startup with neither the dependency prefix nor build tools on PATH.
$previousPath = $env:PATH
$previousQml = $env:QML_IMPORT_PATH
$previousQml2 = $env:QML2_IMPORT_PATH
$previousPlugins = $env:QT_PLUGIN_PATH
$previousLogging = $env:QT_FORCE_STDERR_LOGGING
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $env:QML_IMPORT_PATH = $null
    $env:QML2_IMPORT_PATH = $null
    $env:QT_PLUGIN_PATH = $null
    $env:QT_FORCE_STDERR_LOGGING = '1'
    $startupLog = Join-Path $staging startup.log
    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $exe
    $startInfo.Arguments = '--smoke-test'
    $startInfo.WorkingDirectory = $payload
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardError = $true
    $app = [System.Diagnostics.Process]::Start($startInfo)
    $stderr = $app.StandardError.ReadToEndAsync()
    if (-not $app.WaitForExit(30000)) {
        $app.Kill()
        throw 'Packaged application did not finish its startup test.'
    }
    $stderr.GetAwaiter().GetResult() | Set-Content -LiteralPath $startupLog -Encoding UTF8
    Get-Content -LiteralPath $startupLog
    if (Test-Path "$payload/interface.log") {
        Get-Content "$payload/interface.log"
        Remove-Item -LiteralPath "$payload/interface.log"
    }
    if ($app.ExitCode -ne 0) { throw "Packaged application exited with code $($app.ExitCode)." }
} finally {
    $env:PATH = $previousPath
    $env:QML_IMPORT_PATH = $previousQml
    $env:QML2_IMPORT_PATH = $previousQml2
    $env:QT_PLUGIN_PATH = $previousPlugins
    $env:QT_FORCE_STDERR_LOGGING = $previousLogging
}

Invoke-Checked $InnoCompiler @("/DPayload=$payload", "/DOutputPath=$staging", "/DVersion=$Version", "$PSScriptRoot/tabletka.iss")
Compress-Archive -LiteralPath $payload -DestinationPath "$staging/TABLETKA-Portable-x64.zip"
$dist = if ([System.IO.Path]::IsPathRooted($OutputDirectory)) { $OutputDirectory } else { Join-Path $root $OutputDirectory }
New-Item -ItemType Directory -Force $dist | Out-Null
Copy-Item "$staging/TABLETKA-Setup-x64.exe", "$staging/TABLETKA-Portable-x64.zip" $dist -Force
Write-Host "Application: $exe"
Write-Host "Distribution: $dist"
