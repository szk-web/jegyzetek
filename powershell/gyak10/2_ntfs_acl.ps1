# 2_ntfs_acl.ps1 - C:\Projektek: megosztás, öröklődés ki, Users ki, jogok, 10 tesztfájl

# ===== VÁLTOZÓK =====
$Mappa     = 'C:\Projektek'
$Megosztas = 'Projektek'
$Teljes    = 'PROD\vezeto1'          # FullControl
$Modosit   = 'PROD\G_ProjektTagok'   # Modify
$Torol     = 'BUILTIN\Users'         # ezt a csoportot vesszük le
# ====================

# Mappa + SMB megosztás (Hitelesített felhasználók: teljes hozzáférés)
New-Item -ItemType Directory -Path $Mappa -Force
New-SmbShare -Name $Megosztas -Path $Mappa -FullAccess 'Authenticated Users'

# 1) Öröklődés kikapcsolása, a meglévő jogok megmaradnak (saját jogként)
$Acl = Get-Acl $Mappa
$Acl.SetAccessRuleProtection($true, $true)
Set-Acl -Path $Mappa -AclObject $Acl

# 2) Újraolvasás: az örökölt jogok most már saját jogok, így levehetők
$Acl = Get-Acl $Mappa
$Acl.PurgeAccessRules([System.Security.Principal.NTAccount]$Torol)     # a Users összes joga ki

# 3) Új jogok (a mappára, almappákra és fájlokra: ContainerInherit,ObjectInherit)
$Szabaly1 = New-Object System.Security.AccessControl.FileSystemAccessRule($Teljes, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
$Szabaly2 = New-Object System.Security.AccessControl.FileSystemAccessRule($Modosit, 'Modify', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
$Acl.AddAccessRule($Szabaly1)
$Acl.AddAccessRule($Szabaly2)
Set-Acl -Path $Mappa -AclObject $Acl

# 10 tesztfájl, mindegyikben az aktuális dátum és idő
foreach ($i in 1..10) {
    Get-Date | Out-File -FilePath "$Mappa\adat_$i.txt"
}

# Ellenőrzés
(Get-Acl $Mappa).Access | Select-Object IdentityReference, FileSystemRights, IsInherited
Get-SmbShareAccess -Name $Megosztas
Get-ChildItem $Mappa
