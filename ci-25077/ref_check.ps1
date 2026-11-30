# Usage: ref_check.ps1 <label>
# Reports where d3d11ref.dll exists, copies the first x64 copy found next to
# d3d11_probe.exe (LoadLibrary searches the exe dir first), and asks the
# probe for a REFERENCE device.
param([string]$label)
$log = "out/ref_check.txt"
"===== $label =====" | Tee-Object -Append $log
$sys = Test-Path C:\Windows\System32\d3d11ref.dll
"System32\d3d11ref.dll present: $sys" | Tee-Object -Append $log
$found = Get-ChildItem -Path C:\Windows\System32, C:\Windows\SysWOW64, "C:\Program Files (x86)", "C:\Program Files", C:\ProgramData\chocolatey, $env:TEMP -Recurse -Filter d3d11ref.dll -ErrorAction SilentlyContinue
foreach ($f in $found) {
  $m = [System.IO.File]::ReadAllBytes($f.FullName)
  $pe = [BitConverter]::ToInt32($m, 0x3c)
  $machine = "0x{0:x4}" -f [BitConverter]::ToUInt16($m, $pe + 4)
  "found: $($f.FullName) size=$($f.Length) machine=$machine version=$($f.VersionInfo.FileVersion)" | Tee-Object -Append $log
}
$x64 = $found | Where-Object { $m = [System.IO.File]::ReadAllBytes($_.FullName); $pe = [BitConverter]::ToInt32($m, 0x3c); [BitConverter]::ToUInt16($m, $pe + 4) -eq 0x8664 } | Select-Object -First 1
if ($x64 -and -not $sys) { Copy-Item $x64.FullName ./d3d11ref.dll -Force; "copied $($x64.FullName) next to the probe" | Tee-Object -Append $log }
$env:PROBE_DRIVER = "ref"
./d3d11_probe.exe 2>&1 | Tee-Object -Append $log
