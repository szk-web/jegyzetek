#!/bin/bash
# 4_W_raid0.sh - 2 db 1 GB-os lemez csíkozva (RAID0) LVM-mel: /mnt/W (a W: meghajtó) (19. pont)
# LVM: fizikai kötet (PV) -> kötetcsoport (VG) -> logikai kötet (LV); -i 2 = két lemezre csíkozva

# ===== VÁLTOZÓK =====
MERET_GB=1
CSATOL='/mnt/W'
CIMKE='WEB'
# ====================

BAJT=$((MERET_GB * 1024 * 1024 * 1024))
LEMEZEK=$(lsblk -dbn -o NAME,SIZE,TYPE | awk -v s=$BAJT '$2 == s && $3 == "disk" {printf "/dev/%s ", $1}')
echo "Lemezek: $LEMEZEK"

for d in $LEMEZEK; do wipefs -a -q $d; done
pvcreate -y -ff $LEMEZEK
vgcreate vg_web $LEMEZEK
lvcreate -y -i 2 -l 100%FREE -n lv_web vg_web      # -y: a "Wipe it?" kérdésre igen
mkfs.ext4 -F -q -L $CIMKE /dev/vg_web/lv_web

mkdir -p $CSATOL
echo "/dev/vg_web/lv_web $CSATOL ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload
mount -a

# Ellenőrzés
lvs -o lv_name,vg_name,lv_size,stripes vg_web      # lv_web vg_web ~1.99g 2
df -h $CSATOL                                      # kb. 1.9G, /mnt/W
