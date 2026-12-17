# 5_nat.ps1 - Útválasztás (Routing) + NAT: a kliens a szerveren át éri el az internetet

# ===== VÁLTOZÓK =====
$NatNev   = 'BelsoNAT'
$Halozat  = '172.16.10.0/24'
$Tovabbit = '8.8.8.8'              # DNS-továbbító (külső nevek feloldásához)
# ====================

Install-WindowsFeature -Name Routing -IncludeManagementTools          # 5-15 perc is lehet
New-NetNat -Name $NatNev -InternalIPInterfaceAddressPrefix $Halozat
Set-NetIPInterface -InterfaceAlias 'Belso' -Forwarding Enabled
Set-NetIPInterface -InterfaceAlias 'Kulso' -Forwarding Enabled
Add-DnsServerForwarder -IPAddress $Tovabbit

# Ellenőrzés
Get-NetNat | Select-Object Name, InternalIPInterfaceAddressPrefix, Active | Format-List
Get-DnsServerForwarder | Select-Object IPAddress | Format-List
