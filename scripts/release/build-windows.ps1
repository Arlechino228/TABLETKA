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

$cacheType = 'RelWithDebInfo'
$cacheUrl = "https://files.kde.org/craft/Qt6/26.10/windows/cl/msvc2022/x86_64/$cacheType"
$packages = @(
    'libs/qt6/qtbase', 'libs/qt6/qtdeclarative', 'libs/qt6/qtshadertools', 'libs/qt6/qttools',
    'kde/frameworks/tier1/kirigami', 'kde/frameworks/tier1/kcalendarcore',
    'kde/frameworks/tier3/kiconthemes', 'kde/frameworks/tier1/breeze-icons'
)
Download "$cacheUrl/manifest.json" "$tools/craft-cache.json"
$manifest = Get-Content -Raw -LiteralPath "$tools/craft-cache.json" | ConvertFrom-Json -AsHashtable
$entries = @{}
foreach ($entry in $manifest.packages['windows-cl-msvc2022-x86_64']) {
    $entries[$entry.name] = $entry.build
}
$bootstrapVersions = @{
    'libs/libunistring' = '1.4.2'
    'libs/gettext' = '1.0-2'
}
foreach ($package in ($packages + @($bootstrapVersions.Keys))) {
    $expectedVersion = $bootstrapVersions[$package]
    $binaryBuilds = @($entries[$package] | Where-Object {
        $_.files.Binary.checksum -match '^[a-f0-9]{64}$' -and
            (-not $expectedVersion -or $_.version -eq $expectedVersion)
    })
    if ($binaryBuilds.Count -eq 0) { throw "Official KDE Craft cache is missing $package $expectedVersion." }
}
Write-Host "Using KDE Craft binary cache: $cacheUrl"

Download "https://codeload.github.com/KDE/craft/zip/$craftCommit" "$tools/craft.zip"
Expand-Archive "$tools/craft.zip" $tools
$craftSource = "$tools/craft-$craftCommit"
$bootstrap = "$craftSource/setup/CraftBootstrap.py"
$source = Get-Content -Raw -LiteralPath $bootstrap
# Select the matching cache before bootstrap installs its own dependencies.
$hook = '    boot.writeSettings()'
if ([regex]::Matches($source, [regex]::Escape($hook)).Count -ne 1) {
    throw 'Unexpected pinned Craft bootstrap layout.'
}
$source = $source.Replace($hook, ('    boot.setSettingsValue("Compile", "BuildType", "{0}")' -f $cacheType) + "`n" + $hook)
$hook = '    cmd = []'
if ([regex]::Matches($source, [regex]::Escape($hook)).Count -ne 1) {
    throw 'Unexpected pinned Craft bootstrap command layout.'
}
$source = $source.Replace($hook, ('    cmd = ["--use-cache", "--buildtype", "{0}"]' -f $cacheType))
Set-Content -LiteralPath $bootstrap -Value $source -Encoding utf8 -NoNewline
$env:CRAFT_LOG_FILE = "$tools/craft.log"
& python $bootstrap --prefix $prefix --localDev $craftSource --use-defaults
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& python "$prefix/craft/bin/craft.py" --use-cache --buildtype $cacheType @packages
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
