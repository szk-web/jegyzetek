# 3_riport_es_utemezes.ps1 - napi riport szkript + ütemezett feladat (minden nap 07:00, SYSTEM)

# ===== VÁLTOZÓK =====
$SzkriptMappa = 'C:\Szkriptek'
$Riport       = 'C:\Szkriptek\napi_riport.ps1'
$Feladat      = 'NapiRendszerRiport'
$Ido          = '07:00'
# ====================

New-Item -ItemType Directory -Path $SzkriptMappa -Force

# A riport szkript megírása (a ' '@ közötti szöveg kerül a fájlba; a záró '@ a sor elején legyen!)
@'
# napi_riport.ps1 - aktív AD-felhasználók + leállt automatikus szolgáltatások
$Kimenet = 'C:\Projektek'

Get-ADUser -Filter 'Enabled -eq $true' | Select-Object Name, SamAccountName, UserPrincipalName |
    Export-Csv -Path "$Kimenet\aktiv_felhasznalok.csv" -NoTypeInformation -Encoding UTF8

Get-Service | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -eq 'Stopped' } |
    Select-Object Name, DisplayName, Status, StartType |
    Out-File -FilePath "$Kimenet\leallt_szolgaltatasok.txt" -Encoding UTF8
'@ | Out-File -FilePath $Riport -Encoding UTF8

# Ütemezett feladat: minden nap 07:00, SYSTEM jogosultsággal
$Muvelet  = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File $Riport"
$Inditas  = New-ScheduledTaskTrigger -Daily -At $Ido
$Fiok     = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName $Feladat -Action $Muvelet -Trigger $Inditas -Principal $Fiok

# Próba: azonnali futtatás, majd az eredmény
Start-ScheduledTask -TaskName $Feladat
Start-Sleep -Seconds 15
Get-ScheduledTask -TaskName $Feladat | Get-ScheduledTaskInfo | Select-Object TaskName, LastRunTime, LastTaskResult, NextRunTime
Get-ChildItem C:\Projektek\*.csv, C:\Projektek\*.txt -Exclude adat_*
