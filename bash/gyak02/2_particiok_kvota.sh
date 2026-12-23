#!/bin/bash
# 2_particiok_kvota.sh - 20 GB-os lemez: partíciók F, G, H, I | kvóta az I-n | Megoszt + TanarIr megosztás (8-13. pont)
# A Windowsos meghajtóbetűk helyett csatolási pontok: /mnt/F, /mnt/G, /mnt/H, /mnt/I
# CSAK EGYSZER futtasd: a lemezt újraparticionálja, az fstab és a smb.conf végére ír.

# ===== VÁLTOZÓK =====
MERET_GB=20                          # erről a méretről ismerjük fel az új lemezt
FIGY_KB=7168                         # 7 MB figyelmeztetés (soft) - a setquota KB-ban számol
KORLAT_KB=10240                      # 10 MB korlát (hard): efölött nem írhat
FELHASZNALOK='diak1 diak2 tanar1 tanar2 konyvtaros'
JELSZO='Password123'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install quota samba smbclient acl
# A kvótához kernelmodul kell (quota_v2) - ha hiányzik, a linux-modules-extra csomagban van
modprobe quota_v2 2>/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install linux-modules-extra-$(uname -r)

# Az új lemez megkeresése a mérete alapján (lsblk: bájtban)
BAJT=$((MERET_GB * 1024 * 1024 * 1024))
L=/dev/$(lsblk -dbn -o NAME,SIZE,TYPE | awk -v s=$BAJT '$2 == s && $3 == "disk" {print $1; exit}')
[ "$L" = "/dev/" ] && { echo "HIBA: nincs $MERET_GB GB-os lemez"; exit 1; }
echo "Az új lemez: $L"

# 9) MBR (dos) partíciós tábla: 10 GB elsődleges, 9 GB kiterjesztett, benne 3 / 2 / 1 GB logikai
# sfdisk: a parancsokat a bemenetről olvassa (az fdisk menüje helyett) - a logikaiak száma 5, 6, 7
wipefs -a -q $L
sfdisk -q --wipe always $L <<VEGE2
label: dos
${L}1 : size=10GiB, type=83
${L}2 : size=9GiB, type=5
${L}5 : size=3GiB, type=83
${L}6 : size=2GiB, type=83
${L}7 : size=1GiB, type=83
VEGE2
partprobe $L 2>/dev/null; udevadm settle

# Fájlrendszer (Format-Volume): ext4, címkével. -F: nem kérdez. Az I-n beépített felhasználói kvóta.
mkfs.ext4 -F -q -L Data  ${L}1
mkfs.ext4 -F -q -L Data3 ${L}5
mkfs.ext4 -F -q -L Data2 ${L}6
mkfs.ext4 -F -q -L Data1 -O quota -E quotatype=usrquota ${L}7

# Tartós csatolás UUID alapján (a "meghajtóbetű"); usrquota = a kvóta kikényszerítése
mkdir -p /mnt/F /mnt/G /mnt/H /mnt/I
echo "UUID=$(blkid -s UUID -o value ${L}1) /mnt/F ext4 defaults,nofail 0 2"          >> /etc/fstab
echo "UUID=$(blkid -s UUID -o value ${L}5) /mnt/G ext4 defaults,nofail 0 2"          >> /etc/fstab
echo "UUID=$(blkid -s UUID -o value ${L}6) /mnt/H ext4 defaults,nofail 0 2"          >> /etc/fstab
echo "UUID=$(blkid -s UUID -o value ${L}7) /mnt/I ext4 defaults,nofail,usrquota 0 2" >> /etc/fstab
systemctl daemon-reload
mount -a

# 10) Kvóta az I-n felhasználónként: 7 MB figyelmeztetés, 10 MB korlát (a korlát felett nem ír)
# A 26.04-en a /tmp és /dev/shm is kvótával van csatolva - a quota 4.09 erre "Cannot stat() mounted
# device tmpfs" figyelmeztetést ír minden parancsnál. Nem hiba: a grep -v kiszűri.
quotaon /mnt/I 2>/dev/null           # a usrquota opció már bekapcsolta - ha nem, ez bekapcsolja
for f in $FELHASZNALOK; do
    setquota -u "$f" $FIGY_KB $KORLAT_KB 0 0 /mnt/I 2>&1 | grep -v 'device tmpfs'
done

# 11) Próbamappa a kvóta teszteléséhez: mindenki írhat (1777: a sticky bit miatt csak a sajátját törölheti)
mkdir -p /mnt/I/Kvotateszt
chmod 1777 /mnt/I/Kvotateszt

# 12-13) Megoszt mappa csak a tanároknak, TanarIr Samba-megosztás csak a tanároknak
mkdir -p /mnt/I/Megoszt
chown root:tanarok /mnt/I/Megoszt
setfacl    -m u::rwx,g::rwx,o::--- /mnt/I/Megoszt
setfacl -d -m u::rwx,g::rwx,o::--- /mnt/I/Megoszt
chmod g+s /mnt/I/Megoszt
cat >> /etc/samba/smb.conf <<VEGE2

[TanarIr]
   path = /mnt/I/Megoszt
   valid users = @tanarok
   read only = no
   inherit acls = yes
   create mask = 0777
   directory mask = 0777
VEGE2
for f in $FELHASZNALOK; do
    printf '%s\n%s\n' "$JELSZO" "$JELSZO" | smbpasswd -s -a "$f"
done
systemctl restart smbd

# Ellenőrzés
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS $L   # 10G /mnt/F · 9G (kiterjesztett) · 3G /mnt/G · 2G /mnt/H · 1G /mnt/I
quotaon -p /mnt/I 2>&1 | grep -v 'device tmpfs'       # user quota ... is on
repquota -v -s /mnt/I 2>&1 | grep -v 'device tmpfs'   # -v: azt is, aki még nem írt - mind az 5: 7168K / 10240K
testparm -s 2>/dev/null | grep -A2 'TanarIr'
smbclient -L //localhost -U tanar1%$JELSZO 2>/dev/null | grep TanarIr
