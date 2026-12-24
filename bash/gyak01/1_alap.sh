#!/bin/bash
# 1_alap.sh - IP cim, atjaro, DNS, gepnev, idozona, SSH-szerver (a szerver ES a kliens is ezt hasznalja)
# SSH-n fut: elotte a konzolban kezzel ideiglenes IP + openssh-server (lasd a jegyzet 1. lepeset).
# Ez teszi mindezt tartossa (netplan), es beallitja a gepnevet, az idozonat es az SSH-t.

# ===== VALTOZOK =====
NEV='szerver'                 # a kliensen: kliens
IP='192.168.10.1'             # a kliensen: 192.168.10.10
PREFIX=24
GW='192.168.10.254'           # a gazdagep cime a Vizsga halon (NAT -> internet az apt-hoz)
DNS='8.8.8.8'
# ====================

# Az elso nem-loopback halokartya neve (Hyper-V alatt altalaban eth0)
KARTYA=$(ip -o link show | awk -F': ' '$2 != "lo" {print $2; exit}')

# A telepito altal irt (DHCP-s) netplan fajlok felre, es a cloud-init ne irja vissza oket
mkdir -p /root/netplan-mentes
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
mkdir -p /etc/cloud/cloud.cfg.d
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
echo 'preserve_hostname: true'     > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg

# Statikus IP a netplan-nal (Linuxon ez a New-NetIPAddress megfeleloje)
cat > /etc/netplan/01-vizsga.yaml <<EOF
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
EOF
chmod 600 /etc/netplan/01-vizsga.yaml       # kulonben a netplan figyelmeztet, hogy masok is olvassak
netplan apply                               # NEM netplan try: az visszakerdez (Enter-t var)
sleep 3                                     # a halozat feleledesere var (az apt-nak mar kell)
resolvectl revert "$KARTYA"                 # a konzolon kezzel beirt DNS torlese: az erosebb, mint a netplan

# Gepnev + a sajat nev feloldasa (kulonben a sudo minden futasnal "unable to resolve host"-ot ir)
hostnamectl set-hostname "$NEV"
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV/" /etc/hosts
timedatectl set-timezone Europe/Budapest

# Az apt csak IPv4-en menjen (a Vizsga halon nincs IPv6, kulonben "Network is unreachable")
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4

# SSH-szerver telepitese, kerdes nelkul (a szuz gepen nincs fent - gyakoroljuk)
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install openssh-server
# Jelszavas belepes engedelyezve (a sshd_config.d-ben az elso talalat szamit, ezert 10-es)
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf
sshd -t && systemctl restart ssh            # sshd -t: szintaxis-ellenorzes, csak hibatlan config utan indul ujra

# Ellenorzes
ip -4 -br addr show "$KARTYA"               # eth0 UP 192.168.10.1/24
ip route | grep default                     # default via 192.168.10.254
hostnamectl --static                        # szerver
ping -c 2 -W 2 8.8.8.8                      # 2 received (van internet a NAT-on at; a gazdagep a tuzfala miatt nem valaszol pingre)
ss -tlnp | grep ':22 '                       # LISTEN 0.0.0.0:22 (az ssh figyel)
