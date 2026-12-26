[Environment]::OSVersion.VersionString | Tee-Object out/results.txt
foreach ($l in $env:LANGS.Split(",")) {
  $j = Start-Job { param($l) Install-Language $l } -ArgumentList $l
  if (Wait-Job $j -Timeout 600) { "installed $l" | Tee-Object -Append out/results.txt } else { "timeout $l" | Tee-Object -Append out/results.txt }
  Receive-Job $j 2>&1 | Out-String | Add-Content out/commands.txt
  Step "ui-$l" { New-ItemProperty $desk PreferredUILanguages -PropertyType MultiString -Value $l -Force } { Remove-ItemProperty $desk PreferredUILanguages }
}
