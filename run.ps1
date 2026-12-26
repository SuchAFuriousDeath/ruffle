$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force out | Out-Null
"TraceOutputFileEnable=1`r`nErrorReportingEnable=1`r`nSuppressDebuggerExceptionDialogs=1`r`nMaxWarnings=0`r`n" | Set-Content -NoNewline "$env:USERPROFILE\mm.cfg"
$log = "$env:APPDATA\Macromedia\Flash Player\Logs\flashlog.txt"
$exe = "$env:RUNNER_TEMP\flash.exe"
Invoke-WebRequest "https://fpdownload.macromedia.com/pub/flashplayer/updaters/32/flashplayer_32_sa_debug.exe" -OutFile $exe
if ((Get-FileHash $exe -Algorithm SHA256).Hash -ne "9D51DF0C26E9EC4717A3DA2E184CDE831CA139D49E4A7C2F9E26028F8C4DFA52") { throw "hash" }
$helper = (Resolve-Path "helper/target/release/helper.exe").Path

function Run($tag) {
  "## $tag" | Tee-Object -Append out/results.txt
  "$(& $helper)" | Tee-Object -Append out/results.txt
  foreach ($t in "lang2", "lang1_8") {
    Remove-Item $log -ErrorAction SilentlyContinue
    $p = Start-Process $exe -ArgumentList "`"$((Resolve-Path "swfs/$t.swf").Path)`"" -PassThru
    for ($i = 0; $i -lt 300; $i++) {
      Start-Sleep -Milliseconds 100
      if ((Test-Path $log) -and (Select-String -Quiet -Path $log -Pattern '^Done')) { break }
    }
    if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; $p.WaitForExit() }
    if (Test-Path $log) { Copy-Item $log "out/$tag.$t.txt"; ((Get-Content $log | Select-String '^(avm|server|error)') -join " | ") | Tee-Object -Append out/results.txt } else { "NO LOG $tag $t" | Tee-Object -Append out/results.txt }
  }
}
function Step($tag, [scriptblock]$do, [scriptblock]$undo) {
  try { & $do 2>&1 | Out-String | Add-Content out/commands.txt } catch { "$tag FAILED: $_" | Tee-Object -Append out/results.txt }
  Run $tag
  if ($undo) { try { & $undo 2>&1 | Out-String | Add-Content out/commands.txt } catch { "$tag undo: $_" | Add-Content out/commands.txt } }
}
$desk = "HKCU:\Control Panel\Desktop"
. "./$env:STEPS.ps1"
