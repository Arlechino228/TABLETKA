param([Parameter(Mandatory)][string]$Version)
$ErrorActionPreference = 'Stop'
function Checked([string]$program, [string[]]$arguments) {
    & $program @arguments
    if ($LASTEXITCODE) { throw "$program failed with $LASTEXITCODE" }
}
if ($Version -cnotmatch '^\d+\.\d+\.\d+(-(dev|beta|rc)\.\d+)?$') { throw 'Invalid version' }
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$sdk = "$root/build/sdk"
$qt = "$sdk/6.10.2/msvc2022_64"
$deps = "$sdk/vcpkg/installed/x64-windows"
$inno = "$sdk/inno/tools/ISCC.exe"
New-Item -ItemType Directory -Force $sdk | Out-Null
if (!(Test-Path "$qt/bin/windeployqt.exe")) {
    Checked python @('-m','pip','install','aqtinstall==3.3.0')
    $options = @('-m','aqt','install-qt','windows','desktop','6.10.2','win64_msvc2022_64','-O',$sdk)
    try { Checked python $options }
    catch { Checked python ($options + @('-b','https://qt.mirror.constant.com')) }
}
if (!(Test-Path "$deps/lib/libcrypto.lib") -or !(Test-Path "$deps/lib/archive.lib")) {
    $v = "$root/build/vcpkg-src"
    if (!(Test-Path "$v/.git")) {
        Checked git @('clone','--depth','1','--branch','2026.01.16','https://github.com/microsoft/vcpkg.git',$v)
    }
    if ((git -C $v rev-parse HEAD) -ne '66c0373dc7fca549e5803087b9487edfe3aca0a1') { throw 'Unexpected vcpkg revision' }
    Checked "$v/bootstrap-vcpkg.bat" @('-disableMetrics')
    Checked "$v/vcpkg.exe" @('install','openssl:x64-windows','libarchive[core]:x64-windows','--disable-metrics',"--x-install-root=$sdk/vcpkg/installed")
}
if (!(Test-Path $inno)) {
    $zip = "$root/build/inno.zip"
    Checked curl.exe @('-fsSL','--retry','3','https://api.nuget.org/v3-flatcontainer/tools.innosetup/6.7.3/tools.innosetup.6.7.3.nupkg','-o',$zip)
    if ((Get-FileHash $zip).Hash -ne 'F780898E402FF80612CC8D9FCB8C6E02932BD1CB4C900FFDAA31F9341CFB49F4') { throw 'Invalid compiler archive' }
    Expand-Archive $zip "$sdk/inno" -Force
}
$signature = Get-AuthenticodeSignature $inno
if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'Pyrsys') { throw 'Invalid compiler signature' }
$vswhere = "$([Environment]::GetFolderPath('ProgramFilesX86'))\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw 'Visual Studio 2022 x64 build tools were not found.' }
Import-Module "$vs/Common7/Tools/Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64'
Checked cmake @('--version')
Checked ninja @('--version')
& "$PSScriptRoot/build.ps1" -QtRoot $qt -Deps $deps -InnoCompiler $inno -Version $Version
if ($env:GITHUB_ACTIONS -eq 'true') {
    & "$PSScriptRoot/upgrade.ps1" -Version $Version
}
