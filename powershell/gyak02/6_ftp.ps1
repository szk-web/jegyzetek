# 6_ftp.ps1 - FTP21Anon (névtelen, csak az Upload írható) és FTP2100Tanarok (csak tanárok, SSL is) (28-29. pont)

# ===== VÁLTOZÓK =====
$Ftp      = 'W:\FTP'
$PasvTol  = 50000                     # passzív FTP adatportok (a tűzfalon is megnyitjuk)
$PasvIg   = 50100
# ====================

$Cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq 'CN=szerver' | Select-Object -First 1

# Passzív adatportok + tűzfal (a kliens így tud listázni, le- és feltölteni)
Set-WebConfigurationProperty -PSPath 'IIS:\' -Filter 'system.ftpServer/firewallSupport' -Name 'lowDataChannelPort'  -Value $PasvTol
Set-WebConfigurationProperty -PSPath 'IIS:\' -Filter 'system.ftpServer/firewallSupport' -Name 'highDataChannelPort' -Value $PasvIg
New-NetFirewallRule -DisplayName 'FTP 21, 2100 + passziv' -Direction Inbound -Protocol TCP -LocalPort 21, 2100, "$PasvTol-$PasvIg" -Action Allow

# 28) FTP21Anon: névtelen, 21-es port; olvasni mindenhol, írni csak az Upload-ba
New-WebFtpSite -Name 'FTP21Anon' -Port 21 -PhysicalPath "$Ftp\21Anon"
Set-ItemProperty 'IIS:\Sites\FTP21Anon' -Name ftpServer.security.authentication.anonymousAuthentication.enabled -Value $true
Set-ItemProperty 'IIS:\Sites\FTP21Anon' -Name ftpServer.security.ssl.controlChannelPolicy -Value 'SslAllow'
Set-ItemProperty 'IIS:\Sites\FTP21Anon' -Name ftpServer.security.ssl.dataChannelPolicy -Value 'SslAllow'
Add-WebConfiguration -Filter '/system.ftpServer/security/authorization' -PSPath 'IIS:\' -Location 'FTP21Anon' -Value @{accessType='Allow'; users='?'; permissions='Read'}
Add-WebConfiguration -Filter '/system.ftpServer/security/authorization' -PSPath 'IIS:\' -Location 'FTP21Anon/Upload' -Value @{accessType='Allow'; users='?'; permissions='Read,Write'}

# 29) FTP2100Tanarok: csak a Tanarok csoport (felhasználónév + jelszó), 2100-as port, SSL is
New-WebFtpSite -Name 'FTP2100Tanarok' -Port 2100 -PhysicalPath "$Ftp\2100Tanarok"
Set-ItemProperty 'IIS:\Sites\FTP2100Tanarok' -Name ftpServer.security.authentication.basicAuthentication.enabled -Value $true
Set-ItemProperty 'IIS:\Sites\FTP2100Tanarok' -Name ftpServer.security.ssl.serverCertHash -Value $Cert.Thumbprint
Set-ItemProperty 'IIS:\Sites\FTP2100Tanarok' -Name ftpServer.security.ssl.controlChannelPolicy -Value 'SslAllow'
Set-ItemProperty 'IIS:\Sites\FTP2100Tanarok' -Name ftpServer.security.ssl.dataChannelPolicy -Value 'SslAllow'
Add-WebConfiguration -Filter '/system.ftpServer/security/authorization' -PSPath 'IIS:\' -Location 'FTP2100Tanarok' -Value @{accessType='Allow'; roles='Tanarok'; permissions='Read,Write'}

Restart-Service -Name ftpsvc

# Ellenőrzés
Get-Website | Where-Object Name -like 'FTP*' | Select-Object Name, State, PhysicalPath | Format-Table
curl.exe -sS --list-only ftp://localhost/
curl.exe -sS --list-only --user Tanar1:Password123 ftp://localhost:2100/
