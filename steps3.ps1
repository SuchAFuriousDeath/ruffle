$h32 = (Resolve-Path "helper/target/i686-pc-windows-msvc/release/helper.exe").Path
function ShowUi($n) { $a = "$(& $helper)"; $b = "$(& $h32)"; "$(Get-Date -Format HH:mm:ss) $n native: $a"; "$(Get-Date -Format HH:mm:ss) $n x86:    $b" }
$l = $env:LANGS
New-ItemProperty $desk PreferredUILanguages -PropertyType MultiString -Value $l -Force | Out-Null
$j = Start-Job { param($l) Install-Language $l } -ArgumentList $l
$end = (Get-Date).AddMinutes(17); $after = 0
while ((Get-Date) -lt $end -and $after -lt 3) {
  if ($j.State -ne "Running") { $after++ }
  "---- install $($j.State)" | Tee-Object -Append out/results.txt
  ShowUi "before" | Tee-Object -Append out/results.txt
  Remove-Item $log -ErrorAction SilentlyContinue
  $p = Start-Process $exe -ArgumentList "`"$((Resolve-Path "swfs/lang2.swf").Path)`"" -PassThru
  for ($i = 0; $i -lt 300; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path $log) -and (Select-String -Quiet -Path $log -Pattern '^Done')) { break } }
  if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; $p.WaitForExit() }
  "$(Get-Date -Format HH:mm:ss) FLASH $(Get-Content $log | Select-String '^avm')" | Tee-Object -Append out/results.txt
  ShowUi "after" | Tee-Object -Append out/results.txt
  Start-Sleep 2
}
