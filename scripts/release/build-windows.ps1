$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$public = (Get-Content -Raw -LiteralPath "$root/data/update-public-key.hex").Trim()
if ($public -ne (Get-Content -Raw -LiteralPath "$root/windows/data/update-public-key.hex").Trim()) {
    throw 'Windows source declares a different signing key.'
}
Push-Location "$root/windows"
try {
    if ((git rev-parse HEAD).Trim() -ne $env:WINDOWS_SOURCE) { throw 'Unexpected Windows source commit.' }
    ./packaging/windows/native.ps1 -Version $env:RELEASE_VERSION
    if ((git rev-parse HEAD).Trim() -ne $env:WINDOWS_SOURCE) { throw 'Unexpected Windows source commit.' }
} finally {
    Pop-Location
}
& python scripts/release/pipeline.py record --platform windows --version $env:RELEASE_VERSION --channel $env:RELEASE_CHANNEL --key $public --source $env:WINDOWS_SOURCE --folder windows/dist/windows
exit $LASTEXITCODE
