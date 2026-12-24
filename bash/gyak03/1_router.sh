#!/bin/bash
# 1_router.sh - SZERVER: gépnév dc-server, második (belső) kártya 172.16.20.1, útválasztás + NAT (1.2, 2.2 pont)
# A Windowsos "Útválasztás és távelérés - NAT" megfelelője: ip_forward + nftables masquerade.
# Külső kártya: az eddigi (192.168.10.1, a gazdagép NAT-ján internet) · belső kártya: a Belso switch.

# ===== VÁLTOZÓK =====
NEV='dc-server'
TARTOMANY='szk26.hu'
BELSO_IP='172.16.20.1'
BELSO_HALO='172.16.20.0/24'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a

# Előfeltétel: a külső kártya tartós beállítása (Gyak1 1_alap.sh) - nélküle a netplan apply elvenné
# a kézzel adott ideiglenes IP-t, és megszakadna az SSH
[ -f /etc/netplan/01-vizsga.yaml ] || { echo 'HIBA: előbb a Gyak1 1_alap.sh kell (nincs /etc/netplan/01-vizsga.yaml)'; exit 1; }

# A két kártya: a külső az, amelyiken az alapértelmezett útvonal megy, a belső a másik
KULSO=$(ip route show default | awk '{print $5; exit}')
BELSO=$(ip -o link show | awk -F': ' -v k="$KULSO" '$2 != "lo" && $2 != k {print $2; exit}')
echo "Külső kártya: $KULSO · belső kártya: $BELSO"
[ -z "$BELSO" ] && { echo 'HIBA: nincs második hálókártya (0. lépés a gazdagépen)'; exit 1; }

# 1.2) Belső kártya: fix IP, átjáró NINCS (az a külsőn van)
cat > /etc/netplan/02-belso.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $BELSO:
      dhcp4: false
      dhcp6: false
      addresses: [$BELSO_IP/24]
VEGE2
chmod 600 /etc/netplan/02-belso.yaml
netplan apply
sleep 3

# Gépnév (a feladatban DC-SERVER) + teljes név a tartományban
hostnamectl set-hostname $NEV
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV.$TARTOMANY $NEV/" /etc/hosts

# 2.2) Útválasztás: a kernel továbbítsa a csomagokat a két kártya között (tartósan)
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-router.conf
sysctl -q --system

# NAT: a belső hálóból érkező forgalom a külső kártya címével megy ki (masquerade)
apt-get -y -q -o DPkg::Lock::Timeout=300 install nftables
cat > /etc/nftables.conf <<VEGE2
#!/usr/sbin/nft -f
flush ruleset

table ip nat {
    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        ip saddr $BELSO_HALO oifname "$KULSO" masquerade
    }
}
VEGE2
systemctl enable --now nftables
nft -f /etc/nftables.conf

# Ellenőrzés
ip -4 -br addr                       # eth0 192.168.10.1/24 · eth1 172.16.20.1/24
hostnamectl --static                 # dc-server
sysctl net.ipv4.ip_forward           # = 1
nft list ruleset                     # masquerade sor
ping -c 2 -W 2 8.8.8.8               # a szerver maga kijut
