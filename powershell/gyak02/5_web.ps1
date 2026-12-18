# 5_web.ps1 - W: mappák, webadmin, IIS + FTP, X80 / X443 / X800 weboldalak (20-27. pont)
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!

# ===== VÁLTOZÓK =====
$Www    = 'W:\WWW'
$Ftp    = 'W:\FTP'
$Jelszo = 'Password123'
$Nev    = 'Szili Kinga'
$Alap   = 'Administrators:(OI)(CI)F', 'SYSTEM:(OI)(CI)F'
# ====================

# 20) Mappák
foreach ($m in "$Www\80", "$Www\443", "$Www\800", "$Ftp\21Anon\Download", "$Ftp\21Anon\Upload", "$Ftp\2100Tanarok") {
    New-Item -ItemType Directory -Path $m -Force
}

# 21) webadminok csoport, webadmin felhasználó
New-LocalGroup -Name 'webadminok'
New-LocalUser -Name 'webadmin' -Password (ConvertTo-SecureString $Jelszo -AsPlainText -Force) -PasswordNeverExpires
Add-LocalGroupMember -Group 'webadminok' -Member 'webadmin'

# 22) Jogok: csak a webadminok (teljes) + az IIS olvashat (IIS_IUSRS = alkalmazáskészlet, IUSR = névtelen látogató)
icacls $Www /inheritance:r /grant $Alap 'webadminok:(OI)(CI)F' 'IIS_IUSRS:(OI)(CI)RX' 'IUSR:(OI)(CI)RX'
icacls $Ftp /inheritance:r /grant $Alap 'webadminok:(OI)(CI)F' 'IIS_IUSRS:(OI)(CI)RX' 'IUSR:(OI)(CI)RX'
icacls "$Ftp\21Anon\Upload" /grant 'IUSR:(OI)(CI)M'                 # ide a névtelenek írhatnak
icacls "$Ftp\2100Tanarok"   /grant 'Tanarok:(OI)(CI)M'              # ide a tanárok írhatnak

# 23) IIS + FTP
Install-WindowsFeature -Name Web-Server, Web-FTP-Server, Web-Mgmt-Console -IncludeManagementTools

# 24) Az alapértelmezett webhely leállítása
Stop-Website -Name 'Default Web Site'

# Önaláírt tanúsítvány a https-hez (és az FTP SSL-hez)
$Cert = New-SelfSignedCertificate -DnsName 'szerver', '192.168.10.1' -CertStoreLocation 'Cert:\LocalMachine\My'

# 25) X80: http, 80-as port, személyes adatok
Set-Content -Path "$Www\80\index.html" -Encoding UTF8 -Value @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>X80</title></head><body>
<h1>$Nev</h1><p>Rendszergazda tanuló</p><p>Vizsgafeladat: X80 weboldal</p>
</body></html>
"@
New-Website -Name 'X80' -Port 80 -PhysicalPath "$Www\80"
Start-Website -Name 'X80'

# 26) X443: https, 443-as port, mai órarend táblázatban
Set-Content -Path "$Www\443\index.html" -Encoding UTF8 -Value @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>X443</title></head><body>
<h1>Mai órarend</h1>
<table border="1"><tr><th>Idő</th><th>Tantárgy</th></tr>
<tr><td>9:00-12:00</td><td>PowerShell</td></tr>
<tr><td>13:00-16:00</td><td>Hálózatok</td></tr></table>
</body></html>
"@
New-Website -Name 'X443' -Port 443 -Ssl -PhysicalPath "$Www\443"
(Get-WebBinding -Name 'X443' -Protocol https).AddSslCertificate($Cert.Thumbprint, 'My')

# 27) X800: http a 800-as porton + https (egy port csak egyfélét tud -> https: 8443)
Set-Content -Path "$Www\800\index.html" -Encoding UTF8 -Value "<h1>X800 - $Nev</h1>"
New-Website -Name 'X800' -Port 800 -PhysicalPath "$Www\800"
New-WebBinding -Name 'X800' -Protocol https -Port 8443
(Get-WebBinding -Name 'X800' -Protocol https).AddSslCertificate($Cert.Thumbprint, 'My')

# Tűzfal a 800-as és 8443-as portra (a 80/443-at az IIS telepítése megnyitja)
New-NetFirewallRule -DisplayName 'WWW 800, 8443' -Direction Inbound -Protocol TCP -LocalPort 800, 8443 -Action Allow

# Ellenőrzés
Get-Website | Select-Object Name, State, PhysicalPath | Format-Table
Get-WebBinding | Select-Object protocol, bindingInformation | Format-Table
curl.exe -sS http://localhost
curl.exe -sS -k https://localhost
curl.exe -sS http://localhost:800
