#!/bin/bash
# 5_kliens.sh - KLIENS: Foni nevében tartós K: (Kozos) és I: (Informaciok) a /mnt/K és /mnt/I alá
# Előtte a kliensen is fusson az 1_alap.sh (NEV=kliens, IP=192.168.10.10).

# ===== VÁLTOZÓK =====
SZERVER='192.168.10.1'
FELH='foni'
JELSZO='Password123'
HELYI='vizsga-kliens'               # a kliens felhasználója (telepítéskor megadott név) - az övé lesz a csatolt mappa
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -o DPkg::Lock::Timeout=300 update -q
apt-get -o DPkg::Lock::Timeout=300 install -y -q cifs-utils smbclient

# Jelszófájl (a cmdkey megfelelője) - csak a root olvashatja
printf 'username=%s\npassword=%s\n' "$FELH" "$JELSZO" > /root/.smb-$FELH
chmod 600 /root/.smb-$FELH

# Csatolási pontok (a meghajtóbetűk megfelelője)
mkdir -p /mnt/K /mnt/I

# Tartós csatolás: /etc/fstab (a New-SmbMapping -Persistent megfelelője)
# _netdev = csak a hálózat után csatol · nofail = ha a szerver nem elérhető, a kliens akkor is elindul
OPC="credentials=/root/.smb-$FELH,uid=$HELYI,gid=$HELYI,iocharset=utf8,_netdev,nofail"
echo "//$SZERVER/Kozos       /mnt/K  cifs  $OPC  0  0" >> /etc/fstab
echo "//$SZERVER/Informaciok /mnt/I  cifs  $OPC  0  0" >> /etc/fstab
systemctl daemon-reload
mount -a

# Ellenőrzés
df -h -t cifs                                       # //192.168.10.1/Kozos /mnt/K, //.../Informaciok /mnt/I
sudo -u $HELYI touch /mnt/K/proba_kliens.txt && echo 'K: ír OK'
sudo -u $HELYI touch /mnt/I/proba_kliens.txt && echo 'I: ír OK'
ls -l /mnt/K /mnt/I
