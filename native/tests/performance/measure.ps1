param([string]$Label=(Get-Date -Format yyyyMMdd-HHmmss))
$ErrorActionPreference='Stop'
if($Label -notmatch '^[a-zA-Z0-9_-]+$') { throw 'Invalid label' }
Push-Location "$PSScriptRoot\..\.."
$previous=$env:TABLETKA_BENCH
try {
    if(Get-Process TABLETKA -ErrorAction SilentlyContinue){throw 'Close TABLETKA before testing.'}
    $dir='build\living'
    $output=New-Item -ItemType Directory "build\profile-$Label"
    & cl.exe /nologo /std:c++20 /O2 /EHsc /DUNICODE /D_UNICODE /DNOMINMAX tests\performance\measure.cpp pdh.lib /Fobuild\measure.obj /Febuild\measure.exe
    if($LASTEXITCODE){throw 'Run in an x64 MSVC developer shell.'}
    $env:TABLETKA_BENCH='1'
    Set-Content "$dir\phase" -Value -1
    $p=Start-Process "$dir\TABLETKA.exe" -PassThru
    $d=Get-Process dwm | Where-Object SessionId -eq $p.SessionId
    foreach($i in 0..6){
        $deadline=(Get-Date).AddSeconds(25)
        while((Get-Content "$dir\phase" -Raw) -ne "$i"){
            if($p.HasExited -or (Get-Date) -gt $deadline){throw "Missing phase $i"}
            Start-Sleep -Milliseconds 150
        }
        foreach($proc in @($p,$d)){
            $out=Join-Path $output.FullName "$i-$($proc.ProcessName).txt"
            Start-Process build\measure.exe -WindowStyle Hidden -ArgumentList "$($proc.Id) 8" -RedirectStandardOutput $out
        }
        Start-Sleep -Seconds 7
        $p.Refresh()
        $children=(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.Id)" | Select-Object -ExpandProperty Name) -join ','
        "$i $($p.Id) $($p.WorkingSet64) $($p.PrivateMemorySize64) $($p.Threads.Count) $children" | Add-Content (Join-Path $output.FullName memory.txt)
    }
    $p.WaitForExit()
    Get-Content "$dir\interface.log" -Tail 30 | Select-String '^bench ' | Select-Object -Last 7 | ForEach-Object Line | Set-Content (Join-Path $output.FullName counters.txt)
}finally{
    $env:TABLETKA_BENCH=$previous
    Pop-Location
}
