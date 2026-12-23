#!/bin/bash
# 8_kliens_proba.sh - KLIENS: hálózat, NAT, DNS, Z: (FELADAT), írás, tiltott fájl, belépési idő, zárolás (4.4 pont)

# ===== VÁLTOZÓK =====
SZERVER='172.16.20.1'
JELSZO='Password123'
HELYI='vizsga-kliens'
# ====================

echo '== IP, átjáró, DNS =='
ip -4 -br addr; ip route | grep default
resolvectl status | grep -E 'DNS Servers|DNS Domain' | head -3
echo '== Internet a szerver NAT-ján át =='
ping -c 2 -W 2 $SZERVER
ping -c 2 -W 2 8.8.8.8

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install sshpass cifs-utils smbclient bind9-dnsutils

echo '== DNS: CNAME rekordok, továbbító =='
for n in dc-server www ftp mail; do echo "$n.szk26.hu -> $(dig +short $n.szk26.hu | tr '\n' ' ')"; done
echo "microsoft.com -> $(dig +short microsoft.com | head -2 | tr '\n' ' ')"

echo '== Z: = /mnt/Z (FELADAT, tartósan, diak1 nevében) =='
printf 'username=diak1\npassword=%s\n' "$JELSZO" > /root/.smb-diak1
chmod 600 /root/.smb-diak1
mkdir -p /mnt/Z
grep -q '/mnt/Z ' /etc/fstab || \
    echo "//$SZERVER/FELADAT /mnt/Z cifs credentials=/root/.smb-diak1,uid=$HELYI,gid=$HELYI,iocharset=utf8,_netdev,nofail 0 0" >> /etc/fstab
systemctl daemon-reload
mount -a
df -h -t cifs
ls -l /mnt/Z

cd /tmp; echo proba > proba.txt; echo x > proba.exe
echo '== diak1: olvas, de nem ír =='
smbclient //$SZERVER/FELADAT -U diak1%$JELSZO -c 'ls; put proba.txt diak.txt'
echo '== tanar: ír, de futtathatót nem tölthet fel =='
smbclient //$SZERVER/FELADAT -U tanar%$JELSZO -c 'put proba.txt tanar_kliens.txt; put proba.exe; ls'

SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
echo '== Belépési idő: diak2 (munkanap 8-15) =='
sshpass -p $JELSZO ssh $SSHO diak2@$SZERVER 'date "+diak2 bent: %A %H:%M"' || echo 'diak2: NEM léphet be most'
echo '== Zárolás: diak1, 3 rossz jelszó, utána a jó sem megy =='
for i in 1 2 3; do sshpass -p rossz ssh $SSHO diak1@$SZERVER true 2>/dev/null || echo "rossz jelszó $i: elutasítva"; done
sshpass -p $JELSZO ssh $SSHO diak1@$SZERVER 'echo diak1 bent' || echo 'diak1: ZÁROLVA (helyes) - feloldás a szerveren: faillock --user diak1 --reset'
