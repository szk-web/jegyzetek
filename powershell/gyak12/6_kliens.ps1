# 6_kliens.ps1 - kliens: név, DHCP | tartományba léptetés | ellenőrzés balogh.adam-ként (16-17. pont)

# ===== 1. rész: gépnév, DHCP (Terminal Admin) =====
$GepNev  = 'KN-PC01'                                 # a kliens új neve
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name   # az élő kártya neve
Set-NetIPInterface -InterfaceAlias $Adapter -Dhcp Enabled                             # DHCP be
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ResetServerAddresses             # DNS is DHCP-ről
ipconfig /renew                                                                       # cím kérése most
ipconfig | Select-String 'IPv4'                                                       # 10.10.0.50-99 közötti cím
Rename-Computer -NewName $GepNev -Force -Restart                                      # gépnév + újraindítás

# ===== 2. rész: tartományba léptetés (Terminal Admin) =====
$Domain      = 'keknyil.local'                       # a tartomány neve
$Admin       = 'KEKNYIL\Administrator'               # tartományi rendszergazda
$AdminJelszo = 'Password123'                         # a szerver Administrator jelszava (NEM a Keknyil2026!)
Resolve-DnsName $Domain                              # előbb: 10.10.0.1-et kell adnia
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))   # belépési adat
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart                     # belépés + újraindítás

# ===== 3. rész: ellenőrzés balogh.adam-ként (SIMA PowerShell) =====
whoami                                               # keknyil\balogh.adam
Get-PSDrive H                                        # H: -> \\KN-DC01\Homes\balogh.adam
control                                              # Vezérlőpult: korlátozás miatt nem nyílik meg
ping 8.8.8.8                                         # internet a szerver NAT-ján át
