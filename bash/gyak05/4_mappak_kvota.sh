#!/bin/bash
# 4_mappak_kvota.sh - SZERVER: Sales kvóta 150 MB (kemény), H: = [homes], K: = [Kozos] megosztás

# ===== VÁLTOZÓK =====
CSATOL='/mnt/E'
MINDENKI='biztosito'                 # a Közös mappát ők írják
KVOTAS='g_sales'                     # csak ennek a csoportnak van kvótája
KVOTA_KB=$((150 * 1024))             # 150 MB kemény korlát (HARD)
KOZOS='/mnt/E/Közös'
MEGOSZT='Kozos'
JELSZO='A123456a@'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install quota samba smbclient acl
modprobe quota_v2 2>/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install linux-modules-extra-$(uname -r)

# Kvóta: akinek az elsődleges csoportja a g_sales
quotaon $CSATOL 2>/dev/null
GID=$(getent group $KVOTAS | cut -d: -f3)
for f in $(getent passwd | awk -F: -v g=$GID '$4 == g {print $1}'); do
    setquota -u "$f" 0 $KVOTA_KB 0 0 $CSATOL 2>&1 | grep -v 'device tmpfs'
done

# Közös mappa: minden dolgozó írja
mkdir -p "$KOZOS"
chown root:$MINDENKI "$KOZOS"
setfacl    -m u::rwx,g::rwx,o::--- "$KOZOS"
setfacl -d -m u::rwx,g::rwx,o::--- "$KOZOS"
chmod g+s "$KOZOS"

grep -q '^\[homes\]' /etc/samba/smb.conf || cat >> /etc/samba/smb.conf <<VEGE2

[homes]
   comment = Home mappak (H:)
   browseable = no
   read only = no
   valid users = %S
   create mask = 0700
   directory mask = 0700

[$MEGOSZT]
   comment = Kozos (K:)
   path = $KOZOS
   valid users = @$MINDENKI
   read only = no
   inherit acls = yes
   create mask = 0770
   directory mask = 0770
VEGE2
for f in $(getent group $MINDENKI | cut -d: -f4 | tr ',' ' '); do
    printf '%s\n%s\n' "$JELSZO" "$JELSZO" | smbpasswd -s -a "$f"
done
systemctl restart smbd

# Ellenőrzés
find /mnt/E/Biztosító -maxdepth 2 -type d          # Sales/kiss.attila, Marketing/nagy.peter, HR/kovacs.eva
quotaon -p $CSATOL 2>&1 | grep 'user quota'        # user quota on /mnt/E ... is on
repquota -v -s $CSATOL 2>&1 | grep -E 'hard|kiss|nagy|kovacs'   # csak kiss.attila: hard 150M
testparm -s 2>/dev/null | grep -A8 -E '^\[(homes|Kozos)\]'
smbclient -L //localhost -U kiss.attila%$JELSZO 2>/dev/null | grep -E 'Kozos|kiss'
