#!/bin/bash
# 3_felhasznalok_megosztas.sh - SZERVER: g_tanarok, g_diakok, diak01-05 (ciklussal, első belépéskor jelszócsere),
# tanar01, Tananyagok mappa és megosztás: tanárok írhatják, diákok csak olvashatják

# ===== VÁLTOZÓK =====
DARAB=5
DIAKJELSZO='Diak2026!'
TANAR='tanar01'
TANARJELSZO='Tanar2026!'
MAPPA='/srv/Tananyagok'
MEGOSZT='Tananyagok'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install samba smbclient acl

# Csoportok (az OU-k helyett: oktatas = mindenki)
groupadd -f oktatas
groupadd -f g_tanarok
groupadd -f g_diakok

# Diákok ciklussal: diak01 ... diak05
for i in $(seq -w 1 $(printf '%02d' $DARAB)); do
    F="diak$i"
    id "$F" >/dev/null 2>&1 || useradd -m -s /bin/bash -G oktatas,g_diakok "$F"
    echo "$F:$DIAKJELSZO" | chpasswd
    printf '%s\n%s\n' "$DIAKJELSZO" "$DIAKJELSZO" | smbpasswd -s -a "$F"
    chage -d 0 "$F"                  # első belépéskor kötelező jelszócsere
done

# Tanár
id "$TANAR" >/dev/null 2>&1 || useradd -m -s /bin/bash -G oktatas,g_tanarok "$TANAR"
echo "$TANAR:$TANARJELSZO" | chpasswd
printf '%s\n%s\n' "$TANARJELSZO" "$TANARJELSZO" | smbpasswd -s -a "$TANAR"

# Mappa és fájlrendszerjogok (ACL, örökléssel): tanárok teljes, diákok olvasás, mások semmi
mkdir -p "$MAPPA"
chown root:root "$MAPPA"
setfacl -b "$MAPPA"
setfacl    -m u::rwx,g::---,o::---,g:g_tanarok:rwx,g:g_diakok:r-x "$MAPPA"
setfacl -d -m u::rwx,g::---,o::---,g:g_tanarok:rwx,g:g_diakok:r-x "$MAPPA"
echo 'Üdv a tananyagok között!' > "$MAPPA/olvassel.txt"

# Megosztás: olvasni mindkét csoport, írni csak a tanárok
grep -q "^\[$MEGOSZT\]" /etc/samba/smb.conf || cat >> /etc/samba/smb.conf <<VEGE2

[$MEGOSZT]
   path = $MAPPA
   valid users = @g_tanarok @g_diakok
   read only = yes
   write list = @g_tanarok
   inherit acls = yes
   create mask = 0770
   directory mask = 0770
VEGE2
systemctl restart smbd
ufw allow 445/tcp

# Ellenőrzés
getent group oktatas g_tanarok g_diakok            # tanar01 · diak01-diak05
chage -l diak01 | head -1                          # password must be changed
chage -l $TANAR | head -1                          # sima dátum
getfacl -p "$MAPPA" | grep -v '^$'                 # g_tanarok:rwx, g_diakok:r-x + default sorok
testparm -s 2>/dev/null | grep -A8 "^\[$MEGOSZT\]"
smbclient -L //localhost -U $TANAR%$TANARJELSZO 2>/dev/null | grep $MEGOSZT
ufw status | grep ALLOW | grep -v v6               # 22/tcp, 53, 67/udp, 445/tcp
