#!/bin/bash
# 2_szerepkorok.sh - SZERVER: DNS (bind9: suli.local, két továbbító, oktatas CNAME) és DHCP (.100-.200)
# Az AD DS helyett: a suli.local itt DNS-zóna, a felhasználók helyiek (3. szkript)

# ===== VÁLTOZÓK =====
TARTOMANY='suli.local'
SZERVER='dc-suli-01'
SZERVER_IP='172.16.10.1'
TOVABBITOK='8.8.8.8; 1.1.1.1;'
CNAME='oktatas'                      # oktatas.suli.local -> dc-suli-01
HATOKOR='Tanterem1'
HALO='172.16.10.0'
MASZK='255.255.255.0'
CIMEK='172.16.10.100 172.16.10.200'
ATJARO='172.16.10.254'
BERLET_MP=691200                     # 8 nap (a Windows DHCP alapértéke)
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install bind9 bind9-utils bind9-dnsutils isc-dhcp-server
KARTYA=$(ip route show default | awk '{print $5; exit}')

# DNS: továbbítók + zóna + CNAME
cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    forwarders { $TOVABBITOK };
    forward only;
    allow-query { any; };
    recursion yes;
    dnssec-validation no;
    listen-on { 127.0.0.1; $SZERVER_IP; };
    listen-on-v6 { none; };
};
VEGE2
grep -q "\"$TARTOMANY\"" /etc/bind/named.conf.local || cat >> /etc/bind/named.conf.local <<VEGE2
zone "$TARTOMANY" {
    type master;
    file "/etc/bind/db.$TARTOMANY";
};
VEGE2
cat > /etc/bind/db.$TARTOMANY <<VEGE2
\$TTL 86400
@        IN SOA   $SZERVER.$TARTOMANY. root.$TARTOMANY. ( $(date +%Y%m%d)01 3600 900 604800 86400 )
@        IN NS    $SZERVER.$TARTOMANY.
@        IN A     $SZERVER_IP
$SZERVER IN A     $SZERVER_IP
$CNAME   IN CNAME $SZERVER.$TARTOMANY.
VEGE2
named-checkconf && named-checkzone $TARTOMANY /etc/bind/db.$TARTOMANY
systemctl restart named

# A szerver is a saját DNS-ét használja, keresési tartomány: suli.local
sed -i 's/addresses: \[8\.8\.8\.8\]/addresses: [127.0.0.1]/' /etc/netplan/01-vizsga.yaml
grep -q 'search:' /etc/netplan/01-vizsga.yaml || sed -i "s/^\( *\)addresses: \[127\.0\.0\.1\]/&\n\1search: [$TARTOMANY]/" /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3
resolvectl revert "$KARTYA"

# DHCP-hatókör
sed -i "s/^INTERFACESv4=.*/INTERFACESv4=\"$KARTYA\"/" /etc/default/isc-dhcp-server
cat > /etc/dhcp/dhcpd.conf <<VEGE2
# $HATOKOR
authoritative;
default-lease-time $BERLET_MP;
max-lease-time $BERLET_MP;

subnet $HALO netmask $MASZK {
    range $CIMEK;
    option routers $ATJARO;
    option domain-name-servers $SZERVER_IP;
    option domain-name "$TARTOMANY";
}
VEGE2
dhcpd -t -q -cf /etc/dhcp/dhcpd.conf && echo 'dhcpd.conf: rendben'
systemctl enable -q isc-dhcp-server
systemctl restart isc-dhcp-server

# Tűzfal: DNS és DHCP beengedése
ufw allow 53
ufw allow 67/udp
sleep 2

# Ellenőrzés
systemctl is-active named isc-dhcp-server          # active, active
grep -A1 forwarders /etc/bind/named.conf.options   # 8.8.8.8; 1.1.1.1;
dig +short @$SZERVER_IP $CNAME.$TARTOMANY          # dc-suli-01.suli.local. + 172.16.10.1
dig +short @$SZERVER_IP bme.hu                     # IP-cím: a továbbítón keresztül
resolvectl dns $KARTYA                             # 127.0.0.1
grep -E 'range|routers|name-servers' /etc/dhcp/dhcpd.conf
ss -ulnp | grep ':67 '                             # dhcpd figyel
ufw status | grep ALLOW | grep -v v6               # 22/tcp, 53, 67/udp
