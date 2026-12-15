param(
    [Parameter(Mandatory)][string]$QtRoot,
    [Parameter(Mandatory)][string]$Deps,
    [Parameter(Mandatory)][string]$InnoCompiler,
    [string]$Version = '1.2.0-dev.7',
    [string]$UpdatePublicKey,
    [string]$OutputDirectory = 'dist/windows'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
if (-not $PSBoundParameters.ContainsKey('UpdatePublicKey')) {
    $UpdatePublicKey = (Get-Content -Raw -LiteralPath "$root/data/update-public-key.hex").Trim()
}
$QtRoot = (Resolve-Path $QtRoot).Path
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

$qtBin = Join-Path $QtRoot bin
$Deps = (Resolve-Path $Deps).Path
$env:PATH = "$qtBin;$Deps\bin;$env:PATH"
$qml = Join-Path $QtRoot qml
if ($UpdatePublicKey -notmatch '^[a-f0-9]{64}$' -or
    $UpdatePublicKey -ne (Get-Content -Raw "$root/data/update-public-key.hex").Trim()) {
    throw 'Missing or mismatched release key.'
}
$env:QML_IMPORT_PATH = $qml

$build = Join-Path $root 'build/windows-x64'
Invoke-Checked cmake @('-S', $root, '-B', $build, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
    "-DCMAKE_CXX_COMPILER=$compiler", "-DCMAKE_PREFIX_PATH=$QtRoot;$Deps", "-DOPENSSL_ROOT_DIR=$Deps",
    "-DTABLETKA_VERSION=$Version", "-DTABLETKA_UPDATE_PUBLIC_KEY=$UpdatePublicKey")
Invoke-Checked cmake @('--build', $build, '--parallel', '4')
Invoke-Checked ctest @('--test-dir', $build, '--output-on-failure', '--no-tests=error',
    '-R', '^(cpp_updateverification|cpp_updateclient|reminders|events|audio|forecast|countdown|lyrics|policy|loopback)$')

# Use a fresh staging directory so removed plugins cannot leak from earlier builds.
$staging = Join-Path $build ([guid]::NewGuid().ToString())
$payload = Join-Path $staging TABLETKA
New-Item -ItemType Directory -Path $payload | Out-Null
$exe = Join-Path $payload 'TABLETKA.exe'
Copy-Item "$build/TABLETKA.exe" $exe
Copy-Item "$root/native/assets/LICENSE.txt" "$payload/ASSET-LICENSE.txt"
Copy-Item "$build/tabletka-update-helper.exe" $payload
Copy-Item "$root/LICENSE" $payload
Set-Content -Encoding Ascii "$payload/tabletka.portable" 'TABLETKA'

# Ship the redistributable runtime app-locally so Portable also works on a clean system.
$crt = Get-ChildItem (Join-Path $env:VCToolsRedistDir 'x64') -Directory -Filter 'Microsoft.VC*.CRT' |
    Select-Object -First 1
if (-not $crt) { throw 'The redistributable x64 MSVC runtime directory is missing.' }
Copy-Item "$($crt.FullName)/*.dll" $payload

Invoke-Checked "$qtBin/windeployqt.exe" @(
    '--release', '--no-compiler-runtime', '--plugindir', $payload,
    '--include-plugins', 'qico,qjpeg,qsvg,qsvgicon,qschannelbackend',
    '--exclude-plugins', 'qopensslbackend',
    '--qmldir', "$root/native/qml", '--qmlimport', $qml, $exe
)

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
        if (Test-Path "$Deps/bin/$dll") {
            Copy-Item "$Deps/bin/$dll" $payload
            $queue.Enqueue((Join-Path $payload $dll))
        } elseif (Test-Path "$qtBin/$dll") {
            Copy-Item "$qtBin/$dll" $payload
            $queue.Enqueue((Join-Path $payload $dll))
        } elseif (-not (Test-Path "$env:SystemRoot/System32/$dll")) {
            throw "$binary imports $dll, which is absent from the SDK and Windows."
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
Invoke-Checked python @('-m', 'zipfile', '-c', "$staging/TABLETKA-Portable-x64.zip", $payload)
$dist = if ([System.IO.Path]::IsPathRooted($OutputDirectory)) { $OutputDirectory } else { Join-Path $root $OutputDirectory }
New-Item -ItemType Directory -Force $dist | Out-Null
Copy-Item "$staging/TABLETKA-Setup-x64.exe", "$staging/TABLETKA-Portable-x64.zip" $dist -Force
Invoke-Checked python @("$root/packaging/prepare-update-manifest.py", '--version', $Version,
    '--windows-dir', $dist, '--notes', 'Windows build metadata', '--output', "$dist/TABLETKA-update-windows.json")
$env:TABLETKA_TEST_PACKAGES = $dist
$env:TABLETKA_TEST_VERSION = $Version
try {
    Invoke-Checked ctest @('--test-dir', $build, '--output-on-failure', '--no-tests=error', '-R', '^cpp_updateverification$')
} finally {
    $env:TABLETKA_TEST_PACKAGES = $null
    $env:TABLETKA_TEST_VERSION = $null
}
Write-Host "Application: $exe"
Write-Host "Distribution: $dist"
