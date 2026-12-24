#!/bin/bash
# 7_kliens_alap.sh - KLIENS: tartós IP a belső hálón (172.16.20.120), átjáró és DNS a szerver, gépnév, jelszavas SSH (4.2 pont)
# A Gyak1 1_alap.sh megfelelője a belső hálóra. SSH-n fut (a szerverről beléptél), előtte a konzolon kézi IP + openssh-server.

# ===== VÁLTOZÓK =====
NEV='kliens'
IP='172.16.20.120'
PREFIX=24
GW='172.16.20.1'                     # a szerver belső kártyája (NAT -> internet)
DNS='172.16.20.1'                    # a szerver DNS-e (bind9)
TARTOMANY='szk26.hu'
# ====================

KARTYA=$(ip -o link show | awk -F': ' '$2 != "lo" {print $2; exit}')

# A telepítő netplan fájljai félre, a cloud-init ne írja vissza őket
mkdir -p /root/netplan-mentes
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
mkdir -p /etc/cloud/cloud.cfg.d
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
        addresses: [$DNS]
        search: [$TARTOMANY]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply                        # ugyanaz az IP, mint a kézi: az SSH nem szakad meg
sleep 3
resolvectl revert "$KARTYA"          # a konzolon kézzel beírt DNS törlése: az erősebb, mint a netplan

hostnamectl set-hostname $NEV
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV.$TARTOMANY $NEV/" /etc/hosts
timedatectl set-timezone Europe/Budapest
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf
sshd -t && systemctl restart ssh

# Ellenőrzés
ip -4 -br addr show "$KARTYA"        # eth0 UP 172.16.20.120/24
ip route | grep default              # default via 172.16.20.1
hostnamectl --static                 # kliens
resolvectl status | grep -E 'DNS Servers|DNS Domain' | head -3
ping -c 2 -W 2 8.8.8.8               # 2 received: a szerver NAT-ján át
