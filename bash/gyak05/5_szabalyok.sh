#!/bin/bash
# 5_szabalyok.sh - SZERVER: a három csoportházirend (GPO) megfelelője:
# 1) tűzfal be (ufw) · 2) Sales nem böngészhet (nftables, elsődleges csoport alapján) · 3) Marketing: számológép az asztalon
# FONTOS: az nftables-t ne "restart"-tal indítsd újra - az a tűzfal (ufw) szabályait is törölné. Helyette: nft -f /etc/nftables.conf

# ===== VÁLTOZÓK =====
BELSO_IP='10.200.20.1'
TILTOTT='g_sales'                    # ez a csoport nem böngészhet
ASZTAL='g_marketing'                 # ez a csoport kap számológépet
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=300 install ufw nftables bc
KULSO=$(ip route show default | awk '{print $5; exit}')
BELSO=$(ip -o -4 addr show | awk -v i="$BELSO_IP/24" '$4 == i {print $2; exit}')

# 2) Sales: a 80/443/8080-as portra kimenő kapcsolat tiltva - a felhasználó csoportja alapján (skgid)
GID=$(getent group $TILTOTT | cut -d: -f3)
mkdir -p /etc/nftables.d
cat > /etc/nftables.conf <<VEGE2
#!/usr/sbin/nft -f
include "/etc/nftables.d/*.conf"
VEGE2
cat > /etc/nftables.d/sales.conf <<VEGE2
table inet sales
delete table inet sales
table inet sales {
    chain output {
        type filter hook output priority filter; policy accept;
        meta skgid $GID tcp dport { 80, 443, 8080 } reject with tcp reset
        meta skgid $GID udp dport 443 reject
    }
}
VEGE2
systemctl enable -q nftables
systemctl start nftables
nft -f /etc/nftables.conf

# 1) Tűzfal: alapból minden bejövő tiltva, csak a szükséges szolgáltatások engedélyezve
ufw allow 22/tcp                                   # SSH (előbb engedélyezni, utána bekapcsolni!)
ufw allow in on $BELSO to any port 53              # DNS
ufw allow in on $BELSO to any port 67 proto udp    # DHCP
ufw allow 80/tcp                                   # web (a gazdagép böngészőjéből is: http://192.168.10.1)
ufw allow in on $BELSO to any port 445 proto tcp   # Samba
ufw route allow in on $BELSO out on $KULSO         # a kliens forgalma az internet felé (NAT)
ufw --force enable                                 # --force: nem kérdezi, hogy megszakadhat-e az SSH

# 3) Számológép ikon az asztalra (Desktop mappa) minden marketinges dolgozónak
GID=$(getent group $ASZTAL | cut -d: -f3)
getent passwd | awk -F: -v g=$GID '$4 == g {print $1 ":" $6}' | while IFS=: read -r F OTTHON; do
    install -d -o "$F" -g $ASZTAL "$OTTHON/Desktop"
    cat > "$OTTHON/Desktop/szamologep.desktop" <<VEGE2
[Desktop Entry]
Type=Application
Name=Számológép
Exec=bc -l
Terminal=true
VEGE2
    chown "$F":$ASZTAL "$OTTHON/Desktop/szamologep.desktop"
    chmod 755 "$OTTHON/Desktop/szamologep.desktop"
done

# Ellenőrzés
ufw status verbose                                 # Status: active, deny (incoming), a szabályok
nft list table inet sales                          # reject sorok
ls -l /mnt/E/Biztosító/Marketing/*/Desktop         # szamologep.desktop
