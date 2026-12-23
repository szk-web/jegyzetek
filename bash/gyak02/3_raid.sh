#!/bin/bash
# 3_raid.sh - RAID0 / RAID1 / RAID5 a 3 db 10 GB-os lemezen (mdadm) (15-18. pont)
# Egyszerre egy RAID: a SZINT átírásával háromszor futtatod, közben a gazdagépen kiveszel egy lemezt.

# ===== VÁLTOZÓK =====
SZINT=0                              # 0 = RAID0 (csíkozás) · 1 = RAID1 (tükör) · 5 = RAID5 (paritás)
MERET_GB=10
CSATOL='/mnt/R'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
# Az Ubuntu Serveren az mdadm alapból fent van - csak ha hiányzik, telepítjük (így nem kell az apt zárára várni)
command -v mdadm >/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install mdadm

# A három 10 GB-os lemez
BAJT=$((MERET_GB * 1024 * 1024 * 1024))
LEMEZEK=$(lsblk -dbn -o NAME,SIZE,TYPE | awk -v s=$BAJT '$2 == s && $3 == "disk" {printf "/dev/%s ", $1}')
echo "Lemezek: $LEMEZEK"

# RAID-tömb: --run = nem kérdez ("Continue creating array?"), a régi aláírásokat előbb töröljük
for d in $LEMEZEK; do wipefs -a -q $d; done
mdadm --create /dev/md0 --level=$SZINT --raid-devices=3 --run $LEMEZEK
mkfs.ext4 -F -q -L RAID$SZINT /dev/md0

# Tartós csatolás: nofail = ha a tömb nem indul el, a gép akkor is elindul
# device-timeout=60s: a hiányos (degraded) tömböt az mdadm kb. 30 mp várakozás után indítja el
mkdir -p $CSATOL
echo "UUID=$(blkid -s UUID -o value /dev/md0) $CSATOL ext4 defaults,nofail,x-systemd.device-timeout=60s 0 2" >> /etc/fstab
systemctl daemon-reload
mount -a

# Mappák és fájlok a próbához
mkdir -p $CSATOL/Proba
echo "RAID$SZINT proba $(date)" > $CSATOL/Proba/szoveg.txt
dd if=/dev/zero of=$CSATOL/Proba/nagy.bin bs=1M count=100 status=none
sync

# Rögzítsd: a kötet mérete
cat /proc/mdstat
df -h $CSATOL                        # Size oszlop
ls -l $CSATOL/Proba
