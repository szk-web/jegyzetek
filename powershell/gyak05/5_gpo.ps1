# 5_gpo.ps1 - csoportházirendek: tűzfal be, Sales böngészés tiltás, Marketing számológép ikon
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!

# ===== VÁLTOZÓK =====
$Domain       = 'VIZSGA.LOCAL'
$DN           = 'DC=VIZSGA,DC=LOCAL'
$SalesOU      = 'OU=Sales,OU=Biztosító,DC=VIZSGA,DC=LOCAL'
$MarketingOU  = 'OU=Marketing,OU=Biztosító,DC=VIZSGA,DC=LOCAL'
$TuzfalGPO    = 'Tuzfal_be'
$BongeszGPO   = 'Sales_Bongeszes_tiltas'
$SzamologepGPO= 'Marketing_Szamologep'
# ====================

# 1) Tűzfal bekapcsolása az egész tartományban (számítógép-beállítás -> a tartományhoz linkelve)
New-GPO -Name $TuzfalGPO | New-GPLink -Target $DN
Set-NetFirewallProfile -PolicyStore "$Domain\$TuzfalGPO" -Profile Domain, Private, Public -Enabled True

# 2) Sales: böngészés tiltása (Edge: minden cím tiltva) - felhasználói beállítás a Sales OU-ra
New-GPO -Name $BongeszGPO | New-GPLink -Target $SalesOU
Set-GPRegistryValue -Name $BongeszGPO -Key 'HKCU\Software\Policies\Microsoft\Edge\URLBlocklist' -ValueName '1' -Type String -Value '*'

# 3) Marketing: számológép ikon az asztalon - a GPO létrehozása és linkelése (a parancsikon a GPMC-ben, lásd a jegyzetet)
New-GPO -Name $SzamologepGPO | New-GPLink -Target $MarketingOU

# Ellenőrzés
Get-GPInheritance -Target $SalesOU | Select-Object -ExpandProperty InheritedGpoLinks | Select-Object DisplayName, Target | Format-List
Get-GPInheritance -Target $MarketingOU | Select-Object -ExpandProperty GpoLinks | Select-Object DisplayName | Format-List
Get-NetFirewallProfile -PolicyStore "$Domain\$TuzfalGPO" | Select-Object Name, Enabled | Format-List
