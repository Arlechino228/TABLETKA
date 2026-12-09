$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$prefix = "$root/build/craft"
$craftCommit = '7e2a8b1964fa34b35428462df58b23a01366ce3f'
$tools = "$root/build/tooling"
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
