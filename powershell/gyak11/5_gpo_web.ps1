# 5_gpo_web.ps1 - jelszóházirend, GPO Edge-tiltás, IIS intranet (13-15. pont)
# Ékezet van benne (a weboldal szövege): fájlból futtatás előtt BOM-os átmentés!

# ===== VÁLTOZÓK =====
$Domain   = 'zoldkert.local'
$DN       = 'DC=zoldkert,DC=local'
$MinHossz = 8                                   # legalább 8 karakter
$MaxKor   = '60.00:00:00'                       # legfeljebb 60 napig érvényes
$GPO      = 'Iroda_Bongeszes'
$Cel      = "OU=Iroda,OU=Zoldkert,$DN"          # az Iroda OU
$Tiltott  = 'facebook.com'
$Oldal    = 'Intranet'
$Alias    = 'intranet'                          # intranet.zoldkert.local (a CNAME a 2. szkriptben készült)
$Mappa    = 'C:\inetpub\intranet'
$Tartalom = 'Zöldkert intranet – Szili Kinga'
# ====================

# 13) Tartományi jelszóházirend
Set-ADDefaultDomainPasswordPolicy -Identity $Domain -MinPasswordLength $MinHossz -MaxPasswordAge $MaxKor

# 14) GPO az Iroda OU-ra: Edge-ben a facebook.com tiltva
New-GPO -Name $GPO | New-GPLink -Target $Cel
Set-GPRegistryValue -Name $GPO -Key 'HKCU\Software\Policies\Microsoft\Edge\URLBlocklist' -ValueName '1' -Type String -Value $Tiltott

# 15) IIS: Intranet webhely név alapján
New-Item -ItemType Directory -Path $Mappa -Force
Set-Content -Path "$Mappa\index.html" -Value "<html><head><meta charset=""utf-8""></head><body><h1>$Tartalom</h1></body></html>" -Encoding UTF8
New-Website -Name $Oldal -Port 80 -HostHeader "$Alias.$Domain" -PhysicalPath $Mappa

# Ellenőrzés
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, MaxPasswordAge
(Get-GPInheritance -Target $Cel).GpoLinks | Select-Object DisplayName, Enabled
Get-Website | Select-Object Name, State, PhysicalPath | Format-List
Invoke-WebRequest -Uri "http://$Alias.$Domain" -UseBasicParsing | Select-Object StatusCode
