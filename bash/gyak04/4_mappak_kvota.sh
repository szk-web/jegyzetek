#!/bin/bash
# 4_mappak_kvota.sh - SZERVER: 300 MB-os kemény kvóta a dolgozóknak, H: = [homes], K: = [Kozos] megosztás
# [homes]: beépített Samba-megosztás - mindenki a saját home mappáját kapja, a saját nevén (//vizsga/dolgos.marton)

# ===== VÁLTOZÓK =====
CSATOL='/mnt/E'
CSOPORT='uzletkotok'
KVOTA_KB=$((300 * 1024))             # 300 MB kemény korlát (HARD)
KOZOS='/mnt/E/Közös'
MEGOSZT='Kozos'                      # megosztás neve ékezet nélkül
JELSZO='Vizsga2019'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install quota samba smbclient acl
modprobe quota_v2 2>/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install linux-modules-extra-$(uname -r)
DOLGOZOK=$(getent group $CSOPORT | cut -d: -f4 | tr ',' ' ')

# Kvóta: soft 0 (nincs figyelmeztetés), hard 300 MB
quotaon $CSATOL 2>/dev/null
for f in $DOLGOZOK; do
    setquota -u "$f" 0 $KVOTA_KB 0 0 $CSATOL 2>&1 | grep -v 'device tmpfs'
done

# Közös mappa: az uzletkotok csoport írja
mkdir -p "$KOZOS"
chown root:$CSOPORT "$KOZOS"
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
   valid users = @$CSOPORT
   read only = no
   inherit acls = yes
   create mask = 0770
   directory mask = 0770
VEGE2
for f in $DOLGOZOK; do
    printf '%s\n%s\n' "$JELSZO" "$JELSZO" | smbpasswd -s -a "$f"
done
systemctl restart smbd

# Ellenőrzés
quotaon -p $CSATOL 2>&1 | grep 'user quota'        # user quota on /mnt/E ... is on
repquota -v -s $CSATOL 2>&1 | grep -v 'device tmpfs'    # mindkét dolgozó: soft 0K, hard 300M
testparm -s 2>/dev/null | grep -A8 -E '^\[(homes|Kozos)\]'
smbclient -L //localhost -U dolgos.marton%$JELSZO 2>/dev/null | grep -E 'Kozos|dolgos'   # Kozos + a saját home-ja
