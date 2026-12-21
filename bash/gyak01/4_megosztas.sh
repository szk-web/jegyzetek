#!/bin/bash
# 4_megosztas.sh - Samba: Hasznos, Kozos, Informaciok megosztás + Samba-jelszó minden felhasználónak
# A megosztás mindenkinek írható -> a tényleges jogot a mappa jogai (ACL) adják, mint Windowson az NTFS.
# CSAK EGYSZER futtasd: a megosztásokat a smb.conf végére fűzi (másodszorra duplán lennének).

# ===== VÁLTOZÓK =====
MUNKA='/munka'
FELHASZNALOK='gazd1 gazd2 it1 term1 term2 term3 foni admin teszt'
JELSZO='Password123'
# ====================

# Telepítés kérdések nélkül: noninteractive = nincs párbeszédablak, NEEDRESTART_MODE=a = a
# "melyik szolgáltatást indítsam újra?" ablak sem jön fel, Lock::Timeout = ha a háttérben
# frissítés fut, megvárja (különben azonnal "Could not get lock" hibával kilépne)
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -o DPkg::Lock::Timeout=300 update -q
apt-get -o DPkg::Lock::Timeout=300 install -y -q samba smbclient acl

# Megosztások: inherit acls = az új fájl a mappa öröklődő ACL-jét kapja; create/directory mask = 0777:
# a Samba alapból 0744-re szűkítené az új fájlt (a csoport nem írhatná), így a jogot csak az ACL adja
cat >> /etc/samba/smb.conf <<EOF

[Hasznos]
   path = $MUNKA/hasznos
   read only = no
   inherit acls = yes
   create mask = 0777
   directory mask = 0777

[Kozos]
   path = $MUNKA/kozos
   read only = no
   inherit acls = yes
   create mask = 0777
   directory mask = 0777

[Informaciok]
   path = $MUNKA/informaciok
   read only = no
   inherit acls = yes
   create mask = 0777
   directory mask = 0777
EOF

# Samba-jelszó (a Samba saját jelszót tárol; -s = a bemenetről olvassa, nem kérdez vissza)
for f in $FELHASZNALOK; do
    printf '%s\n%s\n' "$JELSZO" "$JELSZO" | smbpasswd -s -a "$f"
done

ufw allow samba                      # ha a tűzfal (ufw) be van kapcsolva; alapból ki van, akkor csak megjegyzi
systemctl restart smbd

# Ellenőrzés
testparm -s 2>/dev/null | grep -E '^\[|path'          # [Hasznos]  path = /munka/hasznos ...
pdbedit -L                                          # a 9 Samba-felhasználó
smbclient -L //localhost -U foni%$JELSZO            # Hasznos, Kozos, Informaciok Disk
