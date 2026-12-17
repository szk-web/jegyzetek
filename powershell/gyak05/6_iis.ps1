# 6_iis.ps1 - IIS webszerver + marketing.vizsga.local weboldal (Név;Dátum)

# ===== VÁLTOZÓK =====
$Oldal    = 'Marketingoldal'
$Mappa    = 'C:\inetpub\marketingoldal'
$Fejlec   = 'marketing.vizsga.local'
$Zona     = 'vizsga.local'
$Szerver  = 'vizsga2.vizsga.local'
$Nev      = 'Szili Kinga'
$Tartalom = "$Nev;$(Get-Date -Format 'yyyy.MM.dd')"
# ====================

Install-WindowsFeature -Name Web-Server -IncludeManagementTools

# Új weboldal saját mappával, a 80-as porton, a marketing.vizsga.local névre (host header)
New-Item -ItemType Directory -Path $Mappa -Force
Set-Content -Path "$Mappa\index.html" -Value $Tartalom
New-Website -Name $Oldal -Port 80 -HostHeader $Fejlec -PhysicalPath $Mappa

# DNS: a marketing név a szerverre mutasson
Add-DnsServerResourceRecordCName -ZoneName $Zona -Name 'marketing' -HostNameAlias $Szerver

# Ellenőrzés
Get-Website | Select-Object Name, State, PhysicalPath | Format-List
Invoke-WebRequest -Uri 'http://localhost' -UseBasicParsing | Select-Object StatusCode | Format-List
Invoke-WebRequest -Uri "http://$Fejlec" -UseBasicParsing | Select-Object StatusCode, Content | Format-List
