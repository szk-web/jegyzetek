#!/bin/bash
# 6_feladat.sh - SZERVER: FELADAT mappa és megosztás (mindenki olvas, TANAR ír) + futtatható fájlok tiltása (3.1 e-f)
# Az FSRM fájlszűrés megfelelője: a Samba "veto files" - ezeket a fájlokat a megosztáson nem lehet létrehozni.

# ===== VÁLTOZÓK =====
MAPPA='/srv/feladat'
IRO='tanar'
FELHASZNALOK='igazgato diak1 diak2 tanar'
JELSZO='Password123'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=300 install samba smbclient acl

# Mappa: tulajdonos root, mindenki más olvas (o::r-x), a tanár ír (ACL, öröklődve)
mkdir -p $MAPPA
chown root:root $MAPPA
setfacl    -m u::rwx,g::r-x,o::r-x,u:$IRO:rwx $MAPPA
setfacl -d -m u::rwx,g::r-x,o::r-x,u:$IRO:rwx $MAPPA

# Megosztás: alapból csak olvasható, a write list tagja írhat · veto files: tiltott fájlnevek
grep -q '^\[FELADAT\]' /etc/samba/smb.conf || cat >> /etc/samba/smb.conf <<VEGE2

[FELADAT]
   path = $MAPPA
   read only = yes
   write list = $IRO
   inherit acls = yes
   create mask = 0777
   directory mask = 0777
   veto files = /*.exe/*.com/*.bat/*.cmd/*.msi/*.scr/*.vbs/*.ps1/
   delete veto files = no
VEGE2

for f in $FELHASZNALOK; do
    printf '%s\n%s\n' "$JELSZO" "$JELSZO" | smbpasswd -s -a "$f"
done
systemctl restart smbd

# Ellenőrzés
getfacl -p $MAPPA                                  # user:tanar:rwx · other::r-x
testparm -s 2>/dev/null | grep -A8 '^\[FELADAT\]'
sudo -u diak1 touch $MAPPA/diak.txt 2>/dev/null && echo 'diak1 ír: HIBA' || echo 'diak1 nem ír: helyes'
sudo -u tanar touch $MAPPA/tanar.txt && echo 'tanar ír: OK'
