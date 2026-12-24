#!/bin/bash
# 2_dns_dhcp.sh - SZERVER: DNS (bind9): vizsga.local zóna, továbbító · DHCP (isc-dhcp-server): .100-.150, kizárva .120-.130
# Az AD helyett: a tartománynév egy DNS-zóna. A DHCP-ben nincs "kizárás" - két tartományt adunk meg, a .120-.130 kimarad.

# ===== VÁLTOZÓK =====
TARTOMANY='vizsga.local'
SZERVER='vizsga2'
SZERVER_IP='10.200.20.1'
HALO='10.200.20.0'
MASZK='255.255.255.0'
TOVABBITO='8.8.8.8'
TARTOMANY1='10.200.20.100 10.200.20.119'   # .100-.119
TARTOMANY2='10.200.20.131 10.200.20.150'   # .131-.150 (a .120-.130 kimarad = kizárva)
BERLET_MP=28800                            # bérleti idő: 8 óra
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install bind9 bind9-dnsutils isc-dhcp-server
KULSO=$(ip route show default | awk '{print $5; exit}')
BELSO=$(ip -o -4 addr show | awk -v i="$SZERVER_IP/24" '$4 == i {print $2; exit}')

# DNS: csak a belső kártyán és a gépen belül figyel, a külső neveket a továbbítótól kérdezi
cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    listen-on { 127.0.0.1; $SZERVER_IP; };
    listen-on-v6 { none; };
    allow-query { 127.0.0.1; $HALO/24; };
    recursion yes;
    allow-recursion { 127.0.0.1; $HALO/24; };
    forwarders { $TOVABBITO; };
    dnssec-validation auto;
};
VEGE2
cat > /etc/bind/named.conf.local <<VEGE2
zone "$TARTOMANY" {
    type master;
    file "/etc/bind/db.$TARTOMANY";
};
VEGE2
cat > /etc/bind/db.$TARTOMANY <<VEGE2
\$TTL 3600
@         IN SOA   $SZERVER.$TARTOMANY. admin.$TARTOMANY. ( $(date +%Y%m%d)01 3600 900 604800 3600 )
@         IN NS    $SZERVER.$TARTOMANY.
@         IN A     $SZERVER_IP
$SZERVER  IN A     $SZERVER_IP
VEGE2
named-checkconf && named-checkzone $TARTOMANY /etc/bind/db.$TARTOMANY
systemctl restart named

# A szerver is a saját DNS-ét használja, keresési tartomány: vizsga.local
sed -i 's/addresses: \[8\.8\.8\.8\]/addresses: [127.0.0.1]/' /etc/netplan/01-vizsga.yaml
grep -q 'search:' /etc/netplan/01-vizsga.yaml || sed -i "s/^\( *\)addresses: \[127\.0\.0\.1\]/&\n\1search: [$TARTOMANY]/" /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3
resolvectl revert "$KULSO"

# DHCP: melyik kártyán osszon (csak a belsőn!) + a hatókör
sed -i "s/^INTERFACESv4=.*/INTERFACESv4=\"$BELSO\"/" /etc/default/isc-dhcp-server
cat > /etc/dhcp/dhcpd.conf <<VEGE2
# $TARTOMANY - Belso halozat
authoritative;
default-lease-time $BERLET_MP;
max-lease-time $BERLET_MP;

subnet $HALO netmask $MASZK {
    range $TARTOMANY1;
    range $TARTOMANY2;
    option routers $SZERVER_IP;
    option domain-name-servers $SZERVER_IP;
    option domain-name "$TARTOMANY";
}
VEGE2
dhcpd -t -q -cf /etc/dhcp/dhcpd.conf && echo 'dhcpd.conf: rendben'
systemctl enable -q isc-dhcp-server
systemctl restart isc-dhcp-server
sleep 2

# Ellenőrzés
dig +short @$SZERVER_IP $SZERVER.$TARTOMANY        # 10.200.20.1
dig +short @$SZERVER_IP bme.hu                     # IP-cím: a továbbítón keresztül
resolvectl dns $KULSO                              # 127.0.0.1
systemctl is-active named isc-dhcp-server          # active, active
ss -ulnp | grep ':67 '                             # dhcpd figyel
grep INTERFACESv4 /etc/default/isc-dhcp-server     # a belső kártya (eth1)
