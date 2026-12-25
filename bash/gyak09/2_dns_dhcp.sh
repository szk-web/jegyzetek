#!/bin/bash
# 2_dns_dhcp.sh - SZERVER: DNS (biztonsag.local, fordított zóna) és DHCP (kizárás, foglalás). Újra is futtatható.

# ===== VÁLTOZÓK =====
TARTOMANY='biztonsag.local'
SZERVER='gw-dc-01'
IP='172.20.0.1'                       # DNS, DHCP és átjáró a klienseknek
REVZONA='0.20.172.in-addr.arpa'       # a hálózat első 3 száma fordítva
TOVABBITO='8.8.8.8'
HALO='172.20.0.0'
MASZK='255.255.255.0'
# kiosztható címek: .50-.150, kimarad a kizárt .100-.110 és a nyomtatónak foglalt .60
CIMEK='172.20.0.50 172.20.0.59
172.20.0.61 172.20.0.99
172.20.0.111 172.20.0.150'
BERLET_MP=28800                       # bérleti idő: 8 óra
NYOMTATO_IP='172.20.0.60'             # foglalás: ez a gép mindig ezt a címet kapja
NYOMTATO_MAC='00:15:5d:01:02:03'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install bind9 bind9-utils bind9-dnsutils isc-dhcp-server
BELSO=$(ip -o -4 addr show | awk -v i="$IP/" 'index($4, i) == 1 {print $2; exit}')

# DNS: csak a belső hálónak válaszol, a külső neveket továbbkérdezi
cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    listen-on { 127.0.0.1; $IP; };
    listen-on-v6 { none; };
    allow-query { 127.0.0.1; $HALO/24; };
    allow-recursion { 127.0.0.1; $HALO/24; };
    forwarders { $TOVABBITO; };
    dnssec-validation auto;
};
VEGE2
: > /etc/bind/named.conf.local
for z in $TARTOMANY $REVZONA; do
    printf 'zone "%s" { type master; file "/etc/bind/db.%s"; };\n' $z $z >> /etc/bind/named.conf.local
    printf '$TTL 3600\n@ IN SOA %s. admin.%s. ( %s 3600 900 604800 3600 )\n@ IN NS %s.\n' $SZERVER.$TARTOMANY $TARTOMANY $(date +%y%m%d%H%M) $SZERVER.$TARTOMANY > /etc/bind/db.$z
done
echo "$SZERVER IN A $IP
nyomtato IN A $NYOMTATO_IP" >> /etc/bind/db.$TARTOMANY
echo "${IP##*.} IN PTR $SZERVER.$TARTOMANY.
${NYOMTATO_IP##*.} IN PTR nyomtato.$TARTOMANY." >> /etc/bind/db.$REVZONA
named-checkconf
for z in $TARTOMANY $REVZONA; do named-checkzone $z /etc/bind/db.$z; done
systemctl restart named
# A szerver is a saját DNS-ét használja
sed -i 's/addresses: \[8.8.8.8\]/addresses: [127.0.0.1]/' /etc/netplan/01-vizsga.yaml
netplan apply
sleep 5

# DHCP: csak a belső kártyán oszt
sed -i "s/^INTERFACESv4=.*/INTERFACESv4=\"$BELSO\"/" /etc/default/isc-dhcp-server
cat > /etc/dhcp/dhcpd.conf <<VEGE2
authoritative;
default-lease-time $BERLET_MP;
max-lease-time $BERLET_MP;
subnet $HALO netmask $MASZK {
$(echo "$CIMEK" | sed 's/.*/    range &;/')
    option routers $IP;
    option domain-name-servers $IP;
    option domain-name "$TARTOMANY";
}
host nyomtato {
    hardware ethernet $NYOMTATO_MAC;
    fixed-address $NYOMTATO_IP;
}
VEGE2
dhcpd -t -q -cf /etc/dhcp/dhcpd.conf && echo 'dhcpd.conf: rendben'
systemctl enable -q isc-dhcp-server
systemctl restart isc-dhcp-server
sleep 2

echo '== ELLENŐRZÉS =='
systemctl is-active named isc-dhcp-server
echo "$SZERVER.$TARTOMANY -> $(dig +short @$IP $SZERVER.$TARTOMANY)"
echo "$IP -> $(dig +short @$IP -x $IP)"
echo "ubuntu.com -> $(dig +short @$IP ubuntu.com | grep -v ';;' | head -1)"
echo "DHCP-kártya: $BELSO"
grep -E 'range|routers|name-servers|fixed|ethernet' /etc/dhcp/dhcpd.conf
