#!/bin/bash
# 7_nat.sh - SZERVER: útválasztás + NAT: a kliens a szerveren át éri el az internetet
# (A DNS-továbbító már a 2. szkriptben, az átengedés a tűzfalon - ufw route allow - az 5.-ben bekerült.)

# ===== VÁLTOZÓK =====
BELSO_HALO='10.200.20.0/24'
# ====================

KULSO=$(ip route show default | awk '{print $5; exit}')

# A kernel továbbítsa a csomagokat (tartósan). Az ufw saját sysctl-fájlja is van: abban is bekapcsoljuk.
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-router.conf
sed -i 's/^#\?net\/ipv4\/ip_forward=.*/net\/ipv4\/ip_forward=1/' /etc/ufw/sysctl.conf
sysctl -q --system

mkdir -p /etc/nftables.d
cat > /etc/nftables.d/nat.conf <<VEGE2
table ip belsonat
delete table ip belsonat
table ip belsonat {
    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        ip saddr $BELSO_HALO oifname "$KULSO" masquerade
    }
}
VEGE2
nft -f /etc/nftables.conf            # NEM systemctl restart: az a tűzfal szabályait is törölné

# Ellenőrzés
sysctl net.ipv4.ip_forward           # = 1
nft list table ip belsonat           # masquerade sor
ufw status | grep -E 'Status|FWD'    # active · ALLOW FWD
