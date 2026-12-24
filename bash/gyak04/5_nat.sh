#!/bin/bash
# 5_nat.sh - SZERVER: útválasztás + NAT: a kliens a szerveren át éri el az internetet
# (A DNS-továbbító, 8.8.8.8, már a 2. szkriptben bekerült a bind9-be.)

# ===== VÁLTOZÓK =====
BELSO_HALO='172.16.10.0/24'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
command -v nft >/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install nftables
KULSO=$(ip route show default | awk '{print $5; exit}')

# A kernel továbbítsa a csomagokat a két kártya között (tartósan)
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-router.conf
sysctl -q --system

# NAT: a belső hálóból érkező forgalom a külső kártya címével megy ki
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
systemctl enable -q nftables
systemctl restart nftables

# Ellenőrzés
sysctl net.ipv4.ip_forward           # = 1
nft list ruleset | grep masquerade   # ip saddr 172.16.10.0/24 oifname "eth0" masquerade
systemctl is-active nftables         # active
