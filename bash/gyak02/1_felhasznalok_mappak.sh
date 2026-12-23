#!/bin/bash
# 1_felhasznalok_mappak.sh - SZERVER: csoportok, felhasználók, mappák, jogok (1-7. pont)
# rwx = írás is (a Windowsos M) · r-x = olvasás, listázás (RX) · --- = semmi
# Másodszor is futtatható: a meglévő csoportot / felhasználót nem hozza létre újra.

# ===== VÁLTOZÓK =====
JELSZO='Password123'
FELHASZNALOK='diak1 diak2 tanar1 tanar2 konyvtaros'
GYOKER='/megosztasok'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=300 install acl

# 1) Csoportok (-f: ha már van, nem hiba)
groupadd -f tanarok
groupadd -f tanulok

# 2) Felhasználók, jelszó kérdés nélkül (chpasswd)
for f in $FELHASZNALOK; do
    id "$f" >/dev/null 2>&1 || useradd -m -s /bin/bash "$f"
    echo "$f:$JELSZO" | chpasswd
done

# 3) Csoporttagság (-M: a teljes taglista egyszerre)
gpasswd -M tanar1,tanar2 tanarok
gpasswd -M diak1,diak2   tanulok

# 4) Mappák
mkdir -p $GYOKER/tanaroknak $GYOKER/tanuloknak $GYOKER/dkozos
chmod 755 $GYOKER

# 5-7) Jogok: a mappák csoportja a tanarok (írnak mindenhol), a többit ACL adja, más (o::) semmi
chown root:tanarok $GYOKER/tanaroknak $GYOKER/tanuloknak $GYOKER/dkozos
# 5) Tanaroknak: csak a tanárok
setfacl    -m u::rwx,g::rwx,o::---                 $GYOKER/tanaroknak
setfacl -d -m u::rwx,g::rwx,o::---                 $GYOKER/tanaroknak
# 6) Tanuloknak: tanárok írnak, tanulók olvasnak
setfacl    -m u::rwx,g::rwx,o::---,g:tanulok:r-x   $GYOKER/tanuloknak
setfacl -d -m u::rwx,g::rwx,o::---,g:tanulok:r-x   $GYOKER/tanuloknak
# 7) DKozos: tanárok és tanulók is írnak
setfacl    -m u::rwx,g::rwx,o::---,g:tanulok:rwx   $GYOKER/dkozos
setfacl -d -m u::rwx,g::rwx,o::---,g:tanulok:rwx   $GYOKER/dkozos
chmod g+s $GYOKER/tanaroknak $GYOKER/tanuloknak $GYOKER/dkozos

# Ellenőrzés
getent group tanarok tanulok                       # tanarok:x:...:tanar1,tanar2 · tanulok:...:diak1,diak2
ls -l $GYOKER                                      # drwxrws---+ root tanarok
getfacl -p $GYOKER/tanuloknak                      # group::rwx, group:tanulok:r-x, other::---
