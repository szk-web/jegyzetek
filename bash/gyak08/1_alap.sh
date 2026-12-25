#!/bin/bash
# 1_alap.sh - SZERVER (dc-core-01): statikus IP, gépnév, időzóna

# ===== VÁLTOZÓK =====
NEV='dc-core-01'
TARTOMANY='iroda.local'
IP='10.10.10.1/24'
ATJARO='10.10.10.254'
DNS='8.8.8.8'                    # a 3. lépés átállítja a saját DNS-re
KERESES='iroda.local'  # ezekben a tartományokban keres (a .local nevekhez kell)
IDOZONA='Europe/Budapest'
# ====================

# Háttérfrissítés ki (különben fogja az apt-ot): ha éppen fut, megvárjuk
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
while pgrep unattended-upgr >/dev/null; do echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done

# Gépnév, időzóna, apt csak IPv4-en, SSH jelszóval is
mkdir -p /etc/cloud/cloud.cfg.d /root/netplan-mentes
echo 'preserve_hostname: true' > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
hostnamectl set-hostname "$NEV"
sed -i '/^127\.0\.1\.1/d' /etc/hosts
echo "127.0.1.1 $NEV.$TARTOMANY $NEV" >> /etc/hosts
timedatectl set-timezone "$IDOZONA"
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf

# Statikus IP tartósan (netplan); a telepítő régi fájljai félre
KARTYA=$(ip route show default | awk '{print $5; exit}')
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: false
      addresses: [$IP]
      routes: [{to: default, via: $ATJARO}]
      nameservers:
        addresses: [$DNS]
        search: [$KERESES]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 5
resolvectl revert "$KARTYA"           # a konzolon kézzel beírt DNS törlése
sshd -t && systemctl restart ssh

echo '== ELLENŐRZÉS =='
hostname -f                           # a gép teljes neve
ip -4 -br addr show "$KARTYA"         # a cím
ip route | grep default               # az átjáró
resolvectl dns "$KARTYA"              # a DNS
timedatectl | grep 'Time zone'
ping -c 2 -W 2 8.8.8.8 | grep received     # 2 received
