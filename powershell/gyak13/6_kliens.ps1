# 6_kliens.ps1 - kliens: név, DHCP | tartományba léptetés | ellenőrzés (16-17. pont)

# ===== 1. rész: gépnév, DHCP (Terminal Admin) =====
$GepNev  = 'AK-PC01'                                 # a kliens új neve
$Adapter = (Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1).Name   # az élő kártya neve
Set-NetIPInterface -InterfaceAlias $Adapter -Dhcp Enabled                             # DHCP be
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ResetServerAddresses             # DNS is DHCP-ről
ipconfig /renew                                                                       # cím kérése most
Rename-Computer -NewName $GepNev -Force -Restart                                      # gépnév + újraindítás

# ===== 2. rész: tartományba léptetés (Terminal Admin) - a foglalás után =====
$Domain      = 'aranykalasz.local'                   # a tartomány neve
$Admin       = 'ARANYKALASZ\Administrator'           # tartományi rendszergazda
$AdminJelszo = 'Password123'                         # a szerver Administrator jelszava (NEM a DSRM)
ipconfig /renew                                      # a foglalt cím kérése
ipconfig | Select-String 'IPv4'                      # 192.168.30.130
Resolve-DnsName $Domain                              # előbb: 192.168.30.10-et kell adnia
$cred = New-Object System.Management.Automation.PSCredential($Admin, (ConvertTo-SecureString $AdminJelszo -AsPlainText -Force))   # belépési adat
Add-Computer -DomainName $Domain -Credential $cred -Force -Restart                     # belépés + újraindítás

# ===== 3. rész: ellenőrzés kovacs.gabor-ként (SIMA PowerShell) =====
whoami                                               # aranykalasz\kovacs.gabor
Get-PSDrive K                                        # K: -> \\AK-DC01\Kozos
ping AK-DC01                                         # válaszol (helyi hálózatból engedélyezett)
