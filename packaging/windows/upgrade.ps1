param([Parameter(Mandatory)][string]$Version)
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
    throw 'Only run the installation test on a disposable hosted runner.'
}
$registry = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\TABLETKA_is1'
if (Test-Path $registry) { throw 'Existing installation detected.' }
$target = Join-Path $env:RUNNER_TEMP 'TABLETKA upgrade test'
$old = Join-Path $env:RUNNER_TEMP 'dev5.exe'
& curl.exe -fsSL --retry 3 https://github.com/Arlechino228/TABLETKA/releases/download/v1.2.0-dev.5/TABLETKA-Setup-x64.exe -o $old
if ($LASTEXITCODE -or (Get-FileHash $old).Hash -ne 'D73DA84C63B5F9ECD584487C07907ACF904D07F05D79F92E008BDAA57353EBFF') {
    throw 'Invalid dev.5 installer'
}
function Install-TestPackage($file, $expected) {
    $process = Start-Process -FilePath $file -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/NOCLOSEAPPLICATIONS','/TABLETKAUPDATE=1',("/DIR=`"$target`"")) -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -or (Get-ItemProperty $registry).DisplayVersion -ne $expected) {
        throw "Installation failed for $expected"
    }
    foreach ($name in 'TABLETKA.exe','tabletka.inno','tabletka-update-helper.exe') {
        if (!(Test-Path "$target/$name")) { throw "Missing $name in $expected" }
    }
    $location = (Get-ItemProperty $registry).InstallLocation
    if ($location.TrimEnd('\') -ne $target -or (Get-Content -Raw "$target/tabletka.inno").Trim() -ne 'TABLETKA') {
        throw 'Updater cannot identify the installation'
    }
    if (Test-Path "$target/tabletka.portable") { throw 'Incorrect installation mode' }
}
Install-TestPackage $old '1.2.0-dev.5'
Install-TestPackage "$PSScriptRoot/../../dist/windows/TABLETKA-Setup-x64.exe" $Version
if ((Get-Item "$target/TABLETKA.exe").VersionInfo.ProductVersion.Trim() -ne $Version) { throw 'Stale executable' }
$test = Start-Process "$target/TABLETKA.exe" -ArgumentList '--smoke-test' -WindowStyle Hidden -PassThru
if (!$test.WaitForExit(45000) -or $test.ExitCode) { throw 'Upgraded application failed startup' }
