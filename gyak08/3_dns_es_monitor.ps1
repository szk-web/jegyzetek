# 3_dns_es_monitor.ps1 - intranet.local zóna, A rekordok, állapotfigyelés

# ===== VÁLTOZÓK =====
$Zona = 'intranet.local'
# ====================

# Új elsődleges előretekintő zóna (AD-be integrálva, a tartományban replikálódik)
Add-DnsServerPrimaryZone -Name $Zona -ReplicationScope Domain

# A rekordok
Add-DnsServerResourceRecordA -ZoneName $Zona -Name 'portal' -IPv4Address '10.10.10.50'
Add-DnsServerResourceRecordA -ZoneName $Zona -Name 'wiki'   -IPv4Address '10.10.10.51'
Get-DnsServerResourceRecord -ZoneName $Zona -RRType A

# Állapotfigyelő függvény
function Get-SzerverAllapot {
    $Cpu   = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
    $Szabad = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1024)
    Write-Output "CPU terheles: $Cpu %"
    Write-Output "Szabad memoria: $Szabad MB"
    Get-Service -Name ADWS, DNS, NTDS | Select-Object Name, Status
}

# A függvény futtatása
Get-SzerverAllapot
