#!/bin/bash
# 4_mentes.sh - SZERVER: mentési lemez (/mnt/E) és a VallalatiAdatok mentése, ellenőrzéssel
# Újra is futtatható: a lemezt csak először formázza, minden futás egy új mentést készít.

# ===== VÁLTOZÓK =====
FORRAS='/srv/VallalatiAdatok'
CEL='/mnt/E'
CIMKE='Mentes'
MERET_GB=10                          # erről a méretről ismerjük fel a mentési lemezt
# ====================

L=$(lsblk -dbnp -o NAME,SIZE,TYPE | awk -v m=$((MERET_GB * 1024 * 1024 * 1024)) '$2 == m && $3 == "disk" {print $1; exit}')
echo "Mentési lemez: $L"
[ -z "$L" ] && { echo 'HIBA: nincs 10 GB-os lemez (0. lépés)'; exit 1; }
if ! blkid -L $CIMKE >/dev/null; then
    echo 'label: gpt
,,L' | sfdisk -q "$L"
    udevadm settle
    mkfs.ext4 -q -L $CIMKE "${L}1"
    udevadm settle
fi
mkdir -p $CEL
grep -q " $CEL " /etc/fstab || echo "LABEL=$CIMKE $CEL ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload
mount -a
mountpoint $CEL || exit 1
chmod 700 $CEL                       # a mentést csak a root láthatja

# Mentés: tömörített archívum, jogokkal együtt (-p, ACL-ek)
FAJL="$CEL/VallalatiAdatok_$(date +%Y%m%d_%H%M).tar.gz"
echo "Mentés próbafájl $(date)" > "$FORRAS/Kozos/mentes_proba.txt"
tar --acls --xattrs -czpf "$FAJL" --exclude=lost+found -C "$(dirname $FORRAS)" "$(basename $FORRAS)" && echo "Mentés kész: $FAJL"

# Ellenőrzés
df -h $CEL | tail -1                               # /dev/sdb1, kb. 9,8G
ls -lh $CEL/*.tar.gz
tar -tzf "$FAJL"                                   # Penzugy, Logisztika, Kozos + a fájlok
tar --acls --xattrs -dzf "$FAJL" -C "$(dirname $FORRAS)" && echo 'A mentés egyezik az eredetivel'
# Visszaállítási próba egy ideiglenes mappába
rm -rf /tmp/vissza; mkdir /tmp/vissza
tar --acls --xattrs -xzpf "$FAJL" -C /tmp/vissza && cat /tmp/vissza/VallalatiAdatok/Kozos/mentes_proba.txt
rm -rf /tmp/vissza
