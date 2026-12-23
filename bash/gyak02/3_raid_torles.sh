#!/bin/bash
# 3_raid_torles.sh - a RAID-tömb törlése, hogy a következő kör újra a 3 üres lemezzel induljon
MERET_GB=10
CSATOL='/mnt/R'
umount $CSATOL 2>/dev/null
mdadm --stop --scan                  # minden futó tömb leállítása (újraindítás után a neve md127 is lehet)
sed -i "\# $CSATOL #d" /etc/fstab    # a /mnt/R sor törlése az fstab-ból
systemctl daemon-reload
BAJT=$((MERET_GB * 1024 * 1024 * 1024))
for d in $(lsblk -dbn -o NAME,SIZE,TYPE | awk -v s=$BAJT '$2 == s && $3 == "disk" {print "/dev/"$1}'); do
    mdadm --zero-superblock $d 2>/dev/null
    wipefs -a -q $d
done
# Az lsblk az eszközkezelő (udev) tárolt adataiból dolgozik - frissíteni kell, különben a régi "linux_raid_member" látszik
udevadm trigger --subsystem-match=block --action=change; udevadm settle
cat /proc/mdstat                                 # nincs md sor
lsblk -d -o NAME,SIZE,FSTYPE | grep ' 10G'       # 3 lemez, FSTYPE üres
