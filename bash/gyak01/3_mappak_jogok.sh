#!/bin/bash
# 3_mappak_jogok.sh - /munka hat mappával, jogok (az NTFS jogok megfelelője: tulajdonos csoport + ACL)
# rwx = teljes (F) · r-x = olvasás és belépés (RX) · --- = semmi
# setfacl -m  = jog a mappára most · setfacl -d -m = alapértelmezett (öröklődő) jog az új fájlokra
# u:: = tulajdonos (root) · g:: = a mappa csoportja · o:: = mindenki más
# u:foni: = plusz egy felhasználó · g:gazdasagi: = plusz egy csoport · a root mindig mindent elér

# ===== VÁLTOZÓK =====
MUNKA='/munka'
# ====================

# A setfacl/getfacl az "acl" csomagban van - az Ubuntu 26.04 alaptelepítésben nincs fent
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=300 install acl

mkdir -p $MUNKA/gazd $MUNKA/it $MUNKA/term $MUNKA/hasznos $MUNKA/kozos $MUNKA/informaciok
chmod 755 $MUNKA

# Mappák csoportja = a teljes jogú csoport
chown root:gazdasagi $MUNKA/gazd
chown root:it        $MUNKA/it
chown root:termeles  $MUNKA/term
chown root:it        $MUNKA/hasznos
chown root:it        $MUNKA/kozos
chown root:it        $MUNKA/informaciok

# Gazd: Gazdasági F, Foni RX, más semmi
setfacl    -m u::rwx,g::rwx,o::---,u:foni:r-x $MUNKA/gazd
setfacl -d -m u::rwx,g::rwx,o::---,u:foni:r-x $MUNKA/gazd
# IT: csak az IT
setfacl    -m u::rwx,g::rwx,o::---            $MUNKA/it
setfacl -d -m u::rwx,g::rwx,o::---            $MUNKA/it
# Term: Termelés F, Foni F
setfacl    -m u::rwx,g::rwx,o::---,u:foni:rwx $MUNKA/term
setfacl -d -m u::rwx,g::rwx,o::---,u:foni:rwx $MUNKA/term
# Hasznos: IT F, a többi csoport és Foni RX (Teszt, Admin: semmi)
setfacl    -m u::rwx,g::rwx,o::---,g:gazdasagi:r-x,g:termeles:r-x,u:foni:r-x $MUNKA/hasznos
setfacl -d -m u::rwx,g::rwx,o::---,g:gazdasagi:r-x,g:termeles:r-x,u:foni:r-x $MUNKA/hasznos
# Közös: IT és Foni F, a többi csoport RX
setfacl    -m u::rwx,g::rwx,o::---,u:foni:rwx,g:gazdasagi:r-x,g:termeles:r-x $MUNKA/kozos
setfacl -d -m u::rwx,g::rwx,o::---,u:foni:rwx,g:gazdasagi:r-x,g:termeles:r-x $MUNKA/kozos
# Információk: IT és Foni F, mindenki más (Users) RX
setfacl    -m u::rwx,g::rwx,o::r-x,u:foni:rwx $MUNKA/informaciok
setfacl -d -m u::rwx,g::rwx,o::r-x,u:foni:rwx $MUNKA/informaciok

# setgid: a mappában létrejövő fájl a mappa csoportját kapja (nem a létrehozóét)
chmod g+s $MUNKA/gazd $MUNKA/it $MUNKA/term $MUNKA/hasznos $MUNKA/kozos $MUNKA/informaciok

# Ellenőrzés
ls -l $MUNKA                         # a + jel a végén: ACL van rajta
getfacl -p $MUNKA/kozos              # user:foni:rwx, group::rwx, other::r-x
