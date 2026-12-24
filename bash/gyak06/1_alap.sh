#!/bin/bash
# 1_alap.sh - SZERVER (dc-suli-01): statikus IP tartósan, gépnév, időzóna, távoli belépés (SSH), tűzfal
# A Windowsos "távoli asztal + tűzfalszabály" megfelelője: SSH-szerver + ufw allow 22/tcp

# ===== VÁLTOZÓK =====
NEV='dc-suli-01'
TARTOMANY='suli.local'
IP='172.16.10.1'
PREFIX=24
GW='172.16.10.254'
DNS='8.8.8.8'                        # a 2. szkript átállítja a saját DNS-re (127.0.0.1)
# ====================

KARTYA=$(ip route show default | awk '{print $5; exit}')
echo "Hálókártya: $KARTYA"
[ -z "$KARTYA" ] && { echo 'HIBA: nincs alapértelmezett útvonal - előbb a kézi konzolsorok (1.1)'; exit 1; }

# Háttérfrissítés ki. Ha éppen fut, szabályosan leáll (a megkezdett csomagot befejezi) - megvárjuk, különben fogja az apt-ot
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
for i in $(seq 120); do pgrep unattended-upgr >/dev/null || break; echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done
pgrep -a unattended-upgr || echo 'Háttérfrissítés: NEM FUT'

# A telepítő netplan fájljai félre, a cloud-init ne írja vissza őket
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
        addresses: [$DNS]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3
resolvectl revert "$KARTYA"          # a konzolon kézzel beírt DNS erősebb lenne a netplannál

# Gépnév, időzóna, apt csak IPv4-en
hostnamectl set-hostname "$NEV"
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV.$TARTOMANY $NEV/" /etc/hosts
timedatectl set-timezone Europe/Budapest
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4

# Távoli belépés (SSH) jelszóval + tűzfalszabály; előbb az engedélyezés, utána a bekapcsolás
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install openssh-server ufw
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf
sshd -t && systemctl restart ssh
ufw allow 22/tcp
ufw --force enable

# Ellenőrzés
ip -4 -br addr show "$KARTYA"        # 172.16.10.1/24
ip route | grep default              # default via 172.16.10.254
hostnamectl --static                 # dc-suli-01
hostname -f                          # dc-suli-01.suli.local
ss -tlnp | grep ':22 '               # LISTEN: az SSH figyel
ufw status | grep -E 'Status|ALLOW'  # active · 22/tcp ALLOW
ping -c 2 -W 2 8.8.8.8               # 2 received
