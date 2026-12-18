# 4_megosztas.ps1 - megosztások ékezet nélküli névvel (Hasznos, Kozos, Informaciok)
# Ékezetek vannak benne: futtatás előtt BOM-os átmentés (Get-Content -Encoding UTF8 -Raw | Set-Content -Encoding UTF8)!
# A megosztás mindenkinek teljes -> a tényleges jogot az NTFS adja, így hálózaton ugyanaz, mint helyben.

# ===== VÁLTOZÓK =====
$Munka = 'C:\Munka'
# ====================

New-SmbShare -Name 'Hasznos'     -Path "$Munka\Hasznos"     -FullAccess 'Everyone'
New-SmbShare -Name 'Kozos'       -Path "$Munka\Közös"       -FullAccess 'Everyone'
New-SmbShare -Name 'Informaciok' -Path "$Munka\Információk" -FullAccess 'Everyone'

# Ellenőrzés
Get-SmbShare -Name 'Hasznos', 'Kozos', 'Informaciok' | Select-Object Name, Path | Format-List
