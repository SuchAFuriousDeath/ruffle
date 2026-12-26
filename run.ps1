$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force out | Out-Null
"TraceOutputFileEnable=1`r`nSuppressDebuggerExceptionDialogs=1`r`n" | Set-Content -NoNewline "$env:USERPROFILE\mm.cfg"
$log = "$env:APPDATA\Macromedia\Flash Player\Logs\flashlog.txt"
$dir = "$env:RUNNER_TEMP\fp"; New-Item -ItemType Directory -Force $dir | Out-Null
$exe = "$dir\flash.exe"
Invoke-WebRequest "https://fpdownload.macromedia.com/pub/flashplayer/updaters/32/flashplayer_32_sa_debug.exe" -OutFile $exe
if ((Get-FileHash $exe -Algorithm SHA256).Hash -ne "9D51DF0C26E9EC4717A3DA2E184CDE831CA139D49E4A7C2F9E26028F8C4DFA52") { throw "hash" }
$helper = (Resolve-Path "helper/target/release/helper.exe").Path

# Let a manifest next to an .exe override its ANSI codepage.
foreach ($k in "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\SideBySide", "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\SideBySide") {
  reg add $k /v PreferExternalManifest /t REG_DWORD /d 1 /f | Out-Null
}

function Manifest($acp) {
  "<?xml version=`"1.0`" encoding=`"UTF-8`" standalone=`"yes`"?>`n<assembly manifestVersion=`"1.0`" xmlns=`"urn:schemas-microsoft-com:asm.v1`"><application xmlns=`"urn:schemas-microsoft-com:asm.v3`"><windowsSettings><activeCodePage xmlns=`"http://schemas.microsoft.com/SMI/2019/WindowsSettings`">$acp</activeCodePage></windowsSettings></application></assembly>"
}

function Run($tag, $acp) {
  $d = "$dir\$tag"; New-Item -ItemType Directory -Force $d | Out-Null
  Copy-Item $exe "$d\flash.exe"; Copy-Item $helper "$d\helper.exe"
  if ($acp) { foreach ($n in "flash", "helper") { Manifest $acp | Set-Content -NoNewline "$d\$n.exe.manifest" } }
  "${tag}: $(& "$d\helper.exe")" | Tee-Object -Append out/helper.txt
  foreach ($t in "length", "mb", "lv") {
    Remove-Item $log -ErrorAction SilentlyContinue
    $p = Start-Process "$d\flash.exe" -ArgumentList "`"$((Resolve-Path "swfs/$t.swf").Path)`"" -PassThru
    $last = -1; $idle = 0
    for ($i = 0; $i -lt 160 -and -not $p.HasExited; $i++) {
      Start-Sleep -Milliseconds 250
      $c = if (Test-Path $log) { (Get-Item $log).Length } else { 0 }
      if ($c -eq $last) { $idle++ } else { $idle = 0; $last = $c }
      if ($c -gt 0 -and $idle -ge 12) { break }
    }
    if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; $p.WaitForExit() }
    if (Test-Path $log) { Copy-Item $log "out/$tag.$t.txt" } else { "NO LOG $tag $t" | Tee-Object -Append out/helper.txt }
  }
}

[Environment]::OSVersion.VersionString | Tee-Object out/os.txt
$bytes = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($helper))
"helper has an embedded manifest: $($bytes.Contains('urn:schemas-microsoft-com:asm.v1'))" | Tee-Object -Append out/os.txt
& $helper table > out/table.txt
Run "en" $null
Run "en-acp-utf8" "UTF-8"
Run "en-acp-ja" "ja-JP"
Set-Culture ja-JP
Run "user-ja" $null
Set-WinSystemLocale ja-JP
Run "system-ja-no-reboot" $null
Run "system-ja-no-reboot-acp-ja" "ja-JP"
Get-Content out/helper.txt
