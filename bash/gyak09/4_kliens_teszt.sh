#!/bin/bash
# 4_kliens_teszt.sh - KLIENS (kliens-sec): cím DHCP-ről tartósan, gépnév, port- és internetpróba OK / HIBA sorokkal

# ===== VÁLTOZÓK =====
NEV='kliens-sec'
TARTOMANY='biztonsag.local'
SZERVER='gw-dc-01.biztonsag.local'
SZERVER_IP='172.20.0.1'
FELH='sec_admin'
JELSZO='SecAdmin2026!@'
NYITVA='53 22'                        # ezeknek a portoknak elérhetőnek kell lenniük
IDOZONA='Europe/Budapest'
# ====================

# Háttérfrissítés ki (különben fogja az apt-ot): ha éppen fut, megvárjuk
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
while pgrep unattended-upgr >/dev/null; do echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done

# Gépnév (a DHCP előtt: a bérletben már ez szerepel), időzóna, apt csak IPv4-en
mkdir -p /etc/cloud/cloud.cfg.d /root/netplan-mentes
echo 'preserve_hostname: true' > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
hostnamectl set-hostname "$NEV"
sed -i '/^127\.0\.1\.1/d' /etc/hosts
echo "127.0.1.1 $NEV.$TARTOMANY $NEV" >> /etc/hosts
timedatectl set-timezone "$IDOZONA"
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4

# DHCP tartósan; use-domains: a kapott tartománynevet is használja (a .local nevekhez kell)
KARTYA=$(ip route show default | awk '{print $5; exit}')
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: true
      dhcp4-overrides: {use-domains: true}
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 8

# Telepítés: ha ez lefut, az már bizonyítja, hogy a DNS és a NAT működik
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install sshpass

jo()  { [ "$1" = 0 ] && echo "OK    $2" || echo "HIBA  $2"; }
port() { timeout 4 bash -c "</dev/tcp/$SZERVER/$1" 2>/dev/null; }

echo '== ELLENŐRZÉS =='
hostname -f
ip -4 -br addr show "$KARTYA"         # 172.20.0.50-.150 között, de nem .100-.110 és nem .60
ip route | grep default               # default via 172.20.0.1 ... proto dhcp
C=$(getent ahostsv4 $SZERVER | awk '{print $1; exit}'); [ "$C" = "$SZERVER_IP" ]; jo $? "DNS: $SZERVER -> $C"
for p in $NYITVA; do port $p; jo $? "port nyitva: $p"; done
ping -c 2 -W 2 8.8.8.8 >/dev/null; jo $? 'internet a szerver NAT-ján át (ping 8.8.8.8)'
KI=$(sshpass -p "$JELSZO" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o PubkeyAuthentication=no $FELH@$SZERVER whoami)
[ "$KI" = "$FELH" ]; jo $? "$FELH beléphet innen, a belső hálóról"
