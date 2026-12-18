# 4_W_raid0.ps1 - 2 db 1 GB-os lemez csíkozva (RAID0), W: meghajtó (19. pont)
# A Storage Spaces 4 GB alatti lemezt nem fogad, ezért itt a diskpart dinamikus csíkozott kötete.

# ===== VÁLTOZÓK =====
$Meret = 1GB
$Betu  = 'W'
$Cimke = 'WEB'
# ====================

# Szerveren az új lemezek Offline és írásvédett állapotban jönnek - előbb online + MBR inicializálás
Get-Disk | Where-Object Size -eq $Meret | Set-Disk -IsOffline $false
Get-Disk | Where-Object Size -eq $Meret | Set-Disk -IsReadOnly $false
Get-Disk | Where-Object Size -eq $Meret | Initialize-Disk -PartitionStyle MBR

$L = (Get-Disk | Where-Object Size -eq $Meret).Number        # a két 1 GB-os lemez száma
@"
select disk $($L[0])
convert dynamic
select disk $($L[1])
convert dynamic
create volume stripe disk=$($L[0]),$($L[1])
format fs=ntfs quick label=$Cimke
assign letter=$Betu
"@ | diskpart

# Ellenőrzés
Get-Volume -DriveLetter $Betu | Select-Object DriveLetter, FileSystemLabel, FileSystem, Size | Format-List
