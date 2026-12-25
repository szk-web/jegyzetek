#!/bin/bash
# 2_jogok_acl.sh - SZERVER: Projektek mappa: öröklődés ki, mások ki, jogok, Samba-megosztás, 10 tesztfájl. Újra is futtatható.

# ===== VÁLTOZÓK =====
MAPPA='/srv/Projektek'
MEGOSZTAS='Projektek'
TELJES='vezeto1'                      # FullControl: ő a tulajdonos, a jogokat is állíthatja
MODOSIT='g_projekttagok'              # Modify: olvas, ír, töröl
FELHASZNALOK='vezeto1 fejleszto1 tesztelo1'
JELSZO='Prod2026!'                    # a megosztáshoz is ez a jelszó
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install acl samba smbclient

mkdir -p "$MAPPA"
# 1) Öröklődés ki: minden korábbi és a szülőmappától kapott ACL törlése
setfacl -R -b "$MAPPA"
# 2) Users ki: a "mások" (others) jogai 0 · tulajdonos: TELJES · a 2-es (setgid) miatt az új fájlok csoportja is MODOSIT
chown "$TELJES:$MODOSIT" "$MAPPA"
chmod 2770 "$MAPPA"
# 3) Új jogok a mappára és mindenre, ami benne van; a d: sor az alapértelmezés: az új fájlok és almappák ezt öröklik
setfacl -R -m "u:$TELJES:rwX,g:$MODOSIT:rwX,o::-" "$MAPPA"
setfacl -R -d -m "u:$TELJES:rwX,g:$MODOSIT:rwX,o::-" "$MAPPA"

# 10 tesztfájl, mindegyikben az aktuális dátum és idő
for i in $(seq 10); do date '+%F %T' > "$MAPPA/adat_$i.txt"; done

# Megosztás: bármelyik hitelesített felhasználó csatlakozhat, a jogokat a mappa ACL-je dönti el
[ -f /etc/samba/smb.conf.eredeti ] || cp /etc/samba/smb.conf /etc/samba/smb.conf.eredeti
cat > /etc/samba/smb.conf <<VEGE2
[global]
    server string = Prod fajlszerver
    server role = standalone server
    map to guest = never

[$MEGOSZTAS]
    path = $MAPPA
    read only = no
    guest ok = no
    inherit acls = yes
    create mask = 0660
    directory mask = 0770
    map archive = no
VEGE2
for f in $FELHASZNALOK; do printf '%s\n%s\n' "$JELSZO" "$JELSZO" | smbpasswd -s -a "$f"; done
testparm -s 2>/dev/null | sed -n "/\[$MEGOSZTAS\]/,\$p"
systemctl enable -q smbd
systemctl restart smbd

echo '== ELLENŐRZÉS =='
getfacl -p "$MAPPA"
ls -l "$MAPPA"
smbclient -L localhost -U "$TELJES%$JELSZO" 2>/dev/null | grep Disk
