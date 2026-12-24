#!/bin/bash
# 5_kliens.sh - KLIENS (kliens-pu01): statikus IP, gépnév, P: = /mnt/P (kiss.anna), minden szabály próbája

# ===== VÁLTOZÓK =====
NEV='kliens-pu01'
TARTOMANY='cegem.local'
IP='192.168.50.10'
PREFIX=24
GW='192.168.50.254'
DNS='192.168.50.1'
SZERVER="dc-ceg-01.$TARTOMANY"
MEGOSZT='Penzugy$'
FELH='kiss.anna'
JELSZO='Ceg2026!'
HELYI='vizsga-kliens'
IDEGEN_IP='10.99.99.10'              # nem a helyi háló: innen a ping nem megy át
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
KARTYA=$(ip route show default | awk '{print $5; exit}')

# Háttérfrissítés ki. Ha éppen fut, szabályosan leáll (a megkezdett csomagot befejezi) - megvárjuk, különben fogja az apt-ot
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
for i in $(seq 120); do pgrep unattended-upgr >/dev/null || break; echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done
pgrep -a unattended-upgr || echo 'Háttérfrissítés: NEM FUT'

# Statikus IP tartósan, DNS: a szerver, keresési tartomány: cegem.local
mkdir -p /root/netplan-mentes /etc/cloud/cloud.cfg.d
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
echo 'preserve_hostname: true'     > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: false
      dhcp6: false
      addresses: [$IP/$PREFIX]
      routes:
        - to: default
          via: $GW
      nameservers:
        search: [$TARTOMANY]
        addresses: [$DNS]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3
resolvectl revert "$KARTYA"
hostnamectl set-hostname $NEV
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV.$TARTOMANY $NEV/" /etc/hosts
timedatectl set-timezone Europe/Budapest
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4

echo '== Név, háló, DNS =='
hostname -f                                        # kliens-pu01.cegem.local
ip -4 -br addr show $KARTYA                        # 192.168.50.10/24
resolvectl query $SZERVER | head -1                # dc-ceg-01.cegem.local: 192.168.50.1
resolvectl query 192.168.50.1 | head -1            # 192.168.50.1: dc-ceg-01.cegem.local (reverz zóna)

apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install cifs-utils smbclient sshpass

echo "== P: csatolása ($FELH): /mnt/P =="
printf 'username=%s\npassword=%s\n' "$FELH" "$JELSZO" > /root/.smb-penzugy
chmod 600 /root/.smb-penzugy
mkdir -p /mnt/P
grep -q ' /mnt/P ' /etc/fstab || echo "//$SZERVER/$MEGOSZT /mnt/P cifs credentials=/root/.smb-penzugy,uid=$HELYI,gid=$HELYI,iocharset=utf8,_netdev,nofail 0 0" >> /etc/fstab
systemctl daemon-reload
mount -a
df -h -t cifs                                      # /mnt/P, Size 500M (a mappakvóta)
echo "teszt $(date)" > /mnt/P/proba.txt && echo 'írás OK'

echo '== Rejtett megosztás: a listában nem látszik =='
smbclient -L //$SZERVER -U "$FELH%$JELSZO" 2>/dev/null | grep Disk    # csak print$, Penzugy$ nincs
echo '== Multimédia tiltva =='
{ echo x > /mnt/P/zene.mp3; } 2>/dev/null && echo 'HIBA: engedte' || echo 'mp3: NEM ENGEDI (helyes)'
echo '== Mappakvóta: 510 MB nem fér az 500-ba =='
dd if=/dev/zero of=/mnt/P/nagy.bin bs=1M count=510 conv=fsync status=none && echo 'HIBA: engedte' || echo 'Kvóta: NEM ENGEDI (helyes)'
rm -f /mnt/P/nagy.bin
echo '== Ping: csak a helyi hálóról =='
ping -c 2 -W 2 $SZERVER | grep received            # 2 received
ip addr add $IDEGEN_IP/32 dev $KARTYA
ping -c 2 -W 2 -I $IDEGEN_IP $SZERVER | grep received   # 0 received
ip addr del $IDEGEN_IP/32 dev $KARTYA
echo '== "Vezérlőpult" tiltása: rendszerbeállító parancs a szerveren =='
SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
sshpass -p "$JELSZO" ssh $SSHO $FELH@$SZERVER 'echo "$USER bent: $(hostname)"; timedatectl 2>&1 | tail -1'   # Permission denied
