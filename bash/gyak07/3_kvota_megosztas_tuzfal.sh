#!/bin/bash
# 3_kvota_megosztas_tuzfal.sh - SZERVER: rejtett megosztás, 500 MB mappakvóta, multimédia tiltása, ping csak a helyi hálóról

# ===== VÁLTOZÓK =====
GYOKER='/srv/VallalatiAdatok'
MAPPA="$GYOKER/Penzugy"
MEGOSZT='Penzugy$'                   # rejtett: a $ csak név, a rejtést a browseable = no adja
CSOPORT='g_penzugy'
FELHASZNALOK='kiss.anna nagy.bela'
JELSZO='Ceg2026!'
KVOTA_KB=$((500 * 1024))             # 500 MB kemény korlát (HARD)
PROJEKT=50                           # a kvótaprojekt száma (tetszőleges)
TILTOTT='/*.mp3/*.mp4/*.avi/'
HALOZAT='192.168.50.0/24'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install samba smbclient acl quota

# Jogok: csak a csoport (és a root), örökléssel
chown root:$CSOPORT "$MAPPA"
setfacl    -m u::rwx,g::rwx,o::--- "$MAPPA"
setfacl -d -m u::rwx,g::rwx,o::--- "$MAPPA"
chmod g+s "$MAPPA"

# Mappakvóta: a mappa kap egy projektszámot (+P: a benne létrejövő fájlok öröklik), a korlát a projekté
grep -q "^$PROJEKT:" /etc/projects 2>/dev/null || echo "$PROJEKT:$MAPPA" >> /etc/projects
grep -q "^penzugy:" /etc/projid 2>/dev/null    || echo "penzugy:$PROJEKT" >> /etc/projid
chattr -R -p $PROJEKT "$MAPPA"
chattr -R +P "$MAPPA"
quotaon -P "$GYOKER" 2>/dev/null
setquota -P $PROJEKT 0 $KVOTA_KB 0 0 "$GYOKER" 2>&1 | grep -v 'device tmpfs'

# Rejtett megosztás + fájlszűrés (veto files)
grep -qF "[$MEGOSZT]" /etc/samba/smb.conf || cat >> /etc/samba/smb.conf <<VEGE2

[$MEGOSZT]
   path = $MAPPA
   browseable = no
   valid users = @$CSOPORT
   read only = no
   veto files = $TILTOTT
   inherit acls = yes
   create mask = 0770
   directory mask = 0770
VEGE2
for f in $FELHASZNALOK; do printf '%s\n%s\n' "$JELSZO" "$JELSZO" | smbpasswd -s -a "$f"; done
systemctl restart smbd

# Tűzfal: Samba a helyi hálóról; ping (echo-request) csak a helyi alhálózatból
ufw allow from $HALOZAT to any port 445 proto tcp
sed -i "s|^-A ufw-before-input -p icmp --icmp-type echo-request -j ACCEPT|-A ufw-before-input -s $HALOZAT -p icmp --icmp-type echo-request -j ACCEPT|" /etc/ufw/before.rules
ufw reload

# Ellenőrzés
getfacl -p "$MAPPA" | grep -E 'group|flags'        # group: g_penzugy, flags: -s-, group::rwx
lsattr -pd "$MAPPA"                                # 50 ...P... (projektszám + öröklés)
repquota -P -v -s "$GYOKER" 2>&1 | grep -E 'hard|penzugy'   # hard 500M
df -h "$MAPPA" | tail -1                           # Size 500M: a mappa mérete a kvóta
testparm -s 2>/dev/null | grep -A9 'Penzugy\$'
smbclient -L //localhost -U kiss.anna%$JELSZO 2>/dev/null | grep -c Penzugy   # 0: a listában nem látszik (rejtett)
grep 'echo-request' /etc/ufw/before.rules | head -1   # -s 192.168.50.0/24
ufw status | grep ALLOW | grep -v v6
