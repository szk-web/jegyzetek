# 5_gpo_riport.ps1 - tűzfal GPO | Vezérlőpult tiltás GPO | napi riport ütemezve (13-15. pont)

# ===== VÁLTOZÓK =====
$Domain       = 'keknyil.local'                      # a tartomány neve
$DN           = 'DC=keknyil,DC=local'                # tartomány DN-formában
$GPOTuzfal    = 'Tuzfal_Be'                          # 13. pont GPO-ja - a tartományra
$GPOKorlat    = 'Szallitas_Korlat'                   # 14. pont GPO-ja - a Szallitas OU-ra
$CelKorlat    = "OU=Szallitas,OU=Keknyil,$DN"        # a Szallitas OU
$SzkriptMappa = 'C:\Szkriptek'                       # ide kerül a riport szkript
$Riport       = 'C:\Szkriptek\napi_riport.ps1'       # a riport SZKRIPT (nem a CSV!)
$Feladat      = 'NapiRiport'                         # az ütemezett feladat neve
$Ido          = '18:00'                              # minden nap ekkor fut
# ====================

# 13) Tűzfal bekapcsolása GPO-ból, a tartományra kötve
New-GPO -Name $GPOTuzfal | New-GPLink -Target $DN                                     # létrehozás + kötés
Set-NetFirewallProfile -PolicyStore "$Domain\$GPOTuzfal" -Profile Domain, Private, Public -Enabled True   # mindhárom profil be

# 14) Vezérlőpult tiltása, a Szallitas OU-ra kötve
New-GPO -Name $GPOKorlat | New-GPLink -Target $CelKorlat                              # létrehozás + kötés
Set-GPRegistryValue -Name $GPOKorlat -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' -ValueName 'NoControlPanel' -Type DWord -Value 1   # Vezérlőpult tiltva

# 15) Riport szkript + napi ütemezés (a záró '@ a sor LEGELEJÉN!)
New-Item -ItemType Directory -Path $SzkriptMappa -Force                               # a szkript mappája
@'
$Kimenet = 'C:\Riportok'
New-Item -ItemType Directory -Path $Kimenet -Force | Out-Null
Get-ADUser -Filter 'Enabled -eq $true' | Select-Object Name, SamAccountName |
    Export-Csv -Path "$Kimenet\aktiv_felhasznalok.csv" -NoTypeInformation -Encoding UTF8
'@ | Out-File -FilePath $Riport -Encoding UTF8                                         # a fenti sorok a riport szkriptbe
$Muvelet = New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File $Riport"   # mit futtat
$Inditas = New-ScheduledTaskTrigger -Daily -At $Ido                                                                       # mikor: minden nap 18:00
$Fiok    = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest                         # kinek a nevében
Register-ScheduledTask -TaskName $Feladat -Action $Muvelet -Trigger $Inditas -Principal $Fiok                              # regisztrálás
Start-ScheduledTask -TaskName $Feladat                                                # egyszer kézzel is
Start-Sleep -Seconds 15                                                               # várunk, amíg lefut

# Ellenőrzés
(Get-GPInheritance -Target $DN).GpoLinks | Select-Object DisplayName, Enabled         # Tuzfal_Be a tartományon
(Get-GPInheritance -Target $CelKorlat).GpoLinks | Select-Object DisplayName, Enabled  # Szallitas_Korlat a Szallitas OU-n
Get-ScheduledTask -TaskName $Feladat | Get-ScheduledTaskInfo | Select-Object TaskName, LastRunTime, LastTaskResult, NextRunTime   # LastTaskResult 0 = sikeres
Import-Csv 'C:\Riportok\aktiv_felhasznalok.csv'                                       # a riport tartalma
