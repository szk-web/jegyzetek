# 7_kliens.ps1 - kliens: IP | kvóta próba a TanarIr-en Tanar2-vel | weboldalak és FTP próbája
# Az 1. rész rendszergazdai, a 2. és 3. rész SIMA PowerShellben fusson.

# ===== 1. rész: IP, privát hálózat (Terminal (Admin)) =====
$IP = '192.168.10.10'
Set-TimeZone -Id 'Central Europe Standard Time'
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress $IP -PrefixLength 24
Set-NetConnectionProfile -InterfaceAlias $Adapter -NetworkCategory Private

# ===== 2. rész: 14. pont - TanarIr Tanar2-vel, kvóta próba (SIMA PowerShell) =====
$Szerver = '192.168.10.1'
net use T: "\\$Szerver\TanarIr" /user:SZERVER\Tanar2 Password123
# Hálózati meghajtón az fsutil "Access is denied" hibát ad, ezért .NET-tel írunk nullákkal teli fájlt
[IO.File]::WriteAllBytes('T:\tanar2_5mb.bin', (New-Object byte[] 5000000))   # sikerül (5 MB)
[IO.File]::WriteAllBytes('T:\tanar2_8mb.bin', (New-Object byte[] 8000000))   # HIBA: összesen 13 MB > 10 MB kvóta
Get-ChildItem T:\

# ===== 3. rész: weboldalak (25-27.) és FTP (28-29.) próbája (SIMA PowerShell) =====
$Szerver = '192.168.10.1'
curl.exe -sS "http://$Szerver"                           # X80: személyes adatok
curl.exe -sS -k "https://$Szerver"                       # X443: órarend (-k: önaláírt tanúsítvány)
curl.exe -sS "http://${Szerver}:800"                     # X800 http
curl.exe -sS -k "https://${Szerver}:8443"                # X800 https
Set-Content -Path "$env:TEMP\feltolt.txt" -Value 'proba'
curl.exe -sS --list-only "ftp://$Szerver/"                                  # Download, Upload
curl.exe -sS -T "$env:TEMP\feltolt.txt" "ftp://$Szerver/Upload/"            # sikerül
curl.exe -sS -T "$env:TEMP\feltolt.txt" "ftp://$Szerver/Download/"          # HIBA (550): ide nem lehet
curl.exe -sS --list-only --user Tanar1:Password123 "ftp://${Szerver}:2100/"                     # tanár: sikerül
curl.exe -sS --list-only --ssl-reqd -k --user Tanar1:Password123 "ftp://${Szerver}:2100/"      # tanár SSL-lel: sikerül
curl.exe -sS --list-only --user Diak1:Password123 "ftp://${Szerver}:2100/"                      # diák: HIBA (530)
