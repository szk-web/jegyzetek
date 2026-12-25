#!/bin/bash
# 1_infra_alap.sh - SZERVER (dc-prod-01): IP, gépnév, DNS-zóna, csoport, felhasználók. Újra is futtatható.

# ===== VÁLTOZÓK =====
NEV='dc-prod-01'
TARTOMANY='prod.local'
IP='192.168.100.1'
ATJARO='192.168.100.254'
KLIENS='kliens-dev-01'                # a kliens neve és címe a DNS-be
KLIENS_IP='192.168.100.20'
REVZONA='100.168.192.in-addr.arpa'    # a hálózat első 3 száma fordítva
TOVABBITO='8.8.8.8'
CSOPORT='g_projekttagok'
FELHASZNALOK='vezeto1 fejleszto1 tesztelo1'
JELSZO='Prod2026!'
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

# DNS-kiszolgáló: a prod.local és a fordított zóna (AD helyett)
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install bind9 bind9-utils bind9-dnsutils
cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    listen-on-v6 { none; };
    allow-query { 127.0.0.1; localnets; };
    allow-recursion { 127.0.0.1; localnets; };
    forwarders { $TOVABBITO; };
    dnssec-validation auto;
};
VEGE2
: > /etc/bind/named.conf.local
for z in $TARTOMANY $REVZONA; do
    printf 'zone "%s" { type master; file "/etc/bind/db.%s"; };\n' $z $z >> /etc/bind/named.conf.local
    printf '$TTL 3600\n@ IN SOA %s. admin.%s. ( %s 3600 900 604800 3600 )\n@ IN NS %s.\n' $NEV.$TARTOMANY $TARTOMANY $(date +%y%m%d%H%M) $NEV.$TARTOMANY > /etc/bind/db.$z
done
printf '%s IN A %s\n%s IN A %s\n' $NEV $IP $KLIENS $KLIENS_IP >> /etc/bind/db.$TARTOMANY
printf '%s IN PTR %s.\n%s IN PTR %s.\n' ${IP##*.} $NEV.$TARTOMANY ${KLIENS_IP##*.} $KLIENS.$TARTOMANY >> /etc/bind/db.$REVZONA
named-checkconf
for z in $TARTOMANY $REVZONA; do named-checkzone $z /etc/bind/db.$z; done
systemctl restart named

# Statikus IP tartósan (netplan), a DNS a saját gép
KARTYA=$(ip route show default | awk '{print $5; exit}')
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: false
      addresses: [$IP/24]
      routes: [{to: default, via: $ATJARO}]
      nameservers:
        addresses: [127.0.0.1]
        search: [$TARTOMANY]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 5
resolvectl revert "$KARTYA"           # a konzolon kézzel beírt DNS törlése
sshd -t && systemctl restart ssh

# Csoport és felhasználók
groupadd -f "$CSOPORT"
for f in $FELHASZNALOK; do
    id "$f" >/dev/null 2>&1 || useradd -m -s /bin/bash "$f"
    usermod -aG "$CSOPORT" "$f"
    echo "$f:$JELSZO" | chpasswd
done

echo '== ELLENŐRZÉS =='
hostname -f                           # a gép teljes neve
ip -4 -br addr show "$KARTYA"         # a cím
ip route | grep default               # az átjáró
resolvectl dns "$KARTYA"              # a DNS: 127.0.0.1
timedatectl | grep 'Time zone'
ping -c 2 -W 2 8.8.8.8 | grep received     # 2 received
for n in $NEV $KLIENS; do echo "$n.$TARTOMANY -> $(dig +short @127.0.0.1 $n.$TARTOMANY)"; done
echo "$IP -> $(dig +short @127.0.0.1 -x $IP)"
echo "ubuntu.com -> $(dig +short @127.0.0.1 ubuntu.com | grep -v ';;' | head -1)"
getent group "$CSOPORT"               # mindhárom felhasználó
