# 5_gpo_tuzfal.ps1 - Edge-tiltás GPO a Bolt OU-ra | ping csak a helyi hálózatból (14-15. pont)

# ===== VÁLTOZÓK =====
$DN       = 'DC=aranykalasz,DC=local'                # a tartomány DN-formában
$GPO      = 'Bolt_Bongeszes'                         # a GPO neve
$Cel      = "OU=Bolt,OU=Aranykalasz,$DN"             # a Bolt OU
$Tiltott  = 'facebook.com'                           # 1. tiltott cím
$Tiltott2 = 'youtube.com'                            # 2. tiltott cím
$Halozat  = '192.168.30.0/24'                        # ping csak innen
# ====================

# 14) Edge-tiltás GPO
New-GPO -Name $GPO | New-GPLink -Target $Cel                                          # létrehozás + kötés
Set-GPRegistryValue -Name $GPO -Key 'HKCU\Software\Policies\Microsoft\Edge\URLBlocklist' -ValueName '1' -Type String -Value $Tiltott    # 1. cím
Set-GPRegistryValue -Name $GPO -Key 'HKCU\Software\Policies\Microsoft\Edge\URLBlocklist' -ValueName '2' -Type String -Value $Tiltott2   # 2. cím

# 15) Ping csak a helyi hálózatból
New-NetFirewallRule -DisplayName 'Ping a helyi halozatbol' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -RemoteAddress $Halozat -Action Allow   # bejövő ping

# Ellenőrzés
(Get-GPInheritance -Target $Cel).GpoLinks | Select-Object DisplayName, Enabled        # Bolt_Bongeszes a Bolt OU-n
Get-GPRegistryValue -Name $GPO -Key 'HKCU\Software\Policies\Microsoft\Edge\URLBlocklist' | Select-Object ValueName, Value   # 1 facebook, 2 youtube
Get-NetFirewallRule -DisplayName 'Ping a helyi halozatbol' | Select-Object DisplayName, Enabled, Action   # True, Allow
