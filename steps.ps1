[Environment]::OSVersion.VersionString | Tee-Object out/results.txt
Run "base"
Step "culture-ja" { Set-Culture ja-JP } { Set-Culture en-US }
Step "ui-override-ja" { Set-WinUILanguageOverride -Language ja-JP } { Set-WinUILanguageOverride }
$list = Get-WinUserLanguageList
Step "user-list-ja" { Set-WinUserLanguageList ja-JP -Force } { Set-WinUserLanguageList $list -Force }
Step "preferred-ja" { New-ItemProperty $desk PreferredUILanguages -PropertyType MultiString -Value "ja-JP" -Force } { Remove-ItemProperty $desk PreferredUILanguages }
Step "policy-user-ja" { New-Item "HKCU:\Software\Policies\Microsoft\Control Panel\Desktop" -Force; New-ItemProperty "HKCU:\Software\Policies\Microsoft\Control Panel\Desktop" PreferredUILanguages -PropertyType MultiString -Value "ja-JP" -Force } { Remove-Item "HKCU:\Software\Policies\Microsoft\Control Panel\Desktop" -Recurse }
Step "install-language-reg-ja" { Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language" InstallLanguage "0411" } { Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language" InstallLanguage "0409" }
Step "default-language-reg-ja" { Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language" Default "0411" } { Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language" Default "0409" }
Step "system-locale-ja" { Set-WinSystemLocale ja-JP } { Set-WinSystemLocale en-US }
Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Control\MUI\UILanguages" -Recurse | Out-String | Add-Content out/commands.txt
$j = Start-Job { Install-Language ja-JP }
if (Wait-Job $j -Timeout 900) { "Install-Language finished" | Tee-Object -Append out/results.txt } else { "Install-Language timed out" | Tee-Object -Append out/results.txt }
Receive-Job $j 2>&1 | Out-String | Tee-Object -Append out/commands.txt
Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Control\MUI\UILanguages" -Recurse | Out-String | Add-Content out/commands.txt
Run "pack-installed"
Step "pack-ui-override-ja" { Set-WinUILanguageOverride -Language ja-JP } { Set-WinUILanguageOverride }
Step "pack-preferred-ja" { New-ItemProperty $desk PreferredUILanguages -PropertyType MultiString -Value "ja-JP" -Force } { Remove-ItemProperty $desk PreferredUILanguages }
Step "pack-policy-ja" { New-Item "HKCU:\Software\Policies\Microsoft\Control Panel\Desktop" -Force; New-ItemProperty "HKCU:\Software\Policies\Microsoft\Control Panel\Desktop" PreferredUILanguages -PropertyType MultiString -Value "ja-JP" -Force } { Remove-Item "HKCU:\Software\Policies\Microsoft\Control Panel\Desktop" -Recurse }
Step "pack-system-ui-ja" { Set-SystemPreferredUILanguage ja-JP } $null
Get-ItemProperty $desk | Out-String | Add-Content out/commands.txt
