$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$prefix = "$root/windows/build/craft"
$craftCommit = '7e2a8b1964fa34b35428462df58b23a01366ce3f'
$tools = "$root/windows/build/tooling"
New-Item -ItemType Directory -Force $tools | Out-Null

function Download($url, $destination) {
    & curl.exe --fail --location --retry 4 --retry-all-errors --connect-timeout 20 --max-time 180 --output $destination $url
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $url" }
}

# Craft 26.10 lacked the binary cache entry. Seed the source archive using
# GNU's origin server before bootstrap can fall back to the failing mirror.
$cache = "$prefix/download/archives/libs/libunistring"
New-Item -ItemType Directory -Force $cache | Out-Null
$archive = "$cache/libunistring-1.4.2.tar.xz"
Download 'https://ftp.gnu.org/gnu/libunistring/libunistring-1.4.2.tar.xz' $archive
if ((Get-FileHash -Algorithm SHA256 $archive).Hash -ne '5b46e74377ed7409c5b75e7a96f95377b095623b689d8522620927964a41499c') {
    throw 'libunistring SHA-256 mismatch.'
}

Download "https://codeload.github.com/KDE/craft/zip/$craftCommit" "$tools/craft.zip"
Expand-Archive "$tools/craft.zip" $tools
$craftSource = "$tools/craft-$craftCommit"
$env:CRAFT_LOG_FILE = "$tools/craft.log"
& python "$craftSource/setup/CraftBootstrap.py" --prefix $prefix --localDev $craftSource --use-defaults
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& python "$prefix/craft/bin/craft.py" libs/qt6/qtbase libs/qt6/qtdeclarative libs/qt6/qtshadertools libs/qt6/qttools kde/frameworks/tier1/kirigami kde/frameworks/tier1/kcalendarcore kde/frameworks/tier3/kiconthemes kde/frameworks/tier1/breeze-icons
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$setup = "$tools/innosetup.exe"
Download 'https://github.com/jrsoftware/issrc/releases/download/is-6_7_4/innosetup-6.7.4.exe' $setup
$signature = Get-AuthenticodeSignature $setup
if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'Pyrsys') {
    throw 'The Inno Setup download failed signature verification.'
}
$inno = "$root/windows/build/inno"
$installer = Start-Process $setup -ArgumentList /VERYSILENT,/SUPPRESSMSGBOXES,/NORESTART,/CURRENTUSER,/PORTABLE=1,"/DIR=$inno" -Wait -PassThru
if ($installer.ExitCode -ne 0) { exit $installer.ExitCode }

$vswhere = "$([Environment]::GetFolderPath('ProgramFilesX86'))\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw 'Visual Studio 2022 x64 build tools were not found.' }
Import-Module "$vs/Common7/Tools/Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64'
$public = (Get-Content -Raw -LiteralPath "$root/data/update-public-key.hex").Trim()
if ($public -ne (Get-Content -Raw -LiteralPath "$root/windows/data/update-public-key.hex").Trim()) {
    throw 'Windows source declares a different signing key.'
}
Push-Location "$root/windows"
try {
    ./packaging/windows/build.ps1 -CraftRoot $prefix -InnoCompiler "$inno/ISCC.exe" -Version $env:RELEASE_VERSION -UpdatePublicKey $public
    if ((git rev-parse HEAD).Trim() -ne $env:WINDOWS_SOURCE) { throw 'Unexpected Windows source commit.' }
} finally {
    Pop-Location
}
& python scripts/release/pipeline.py record --platform windows --version $env:RELEASE_VERSION --channel $env:RELEASE_CHANNEL --key $public --source $env:WINDOWS_SOURCE --folder windows/dist/windows
exit $LASTEXITCODE
