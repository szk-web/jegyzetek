#!/bin/bash
# 2_dns.sh - SZERVER: DNS-szerver (bind9): szk26.hu zóna, csak a belső kártyán figyel, továbbítók, CNAME rekordok (2.3 pont)
# A Windowsos AD-s DNS helyett: a zóna egy szövegfájl (/etc/bind/db.szk26.hu).

# ===== VÁLTOZÓK =====
TARTOMANY='szk26.hu'
SZERVER='dc-server'
SZERVER_IP='172.16.20.1'
KLIENS='kliens'
KLIENS_IP='172.16.20.120'
BELSO_HALO='172.16.20.0/24'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install bind9 bind9-dnsutils

# a) csak a belső kártyán (és a gépen belül, 127.0.0.1) figyel · b) továbbítók: a Google DNS
cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    listen-on { 127.0.0.1; $SZERVER_IP; };
    listen-on-v6 { none; };
    allow-query { 127.0.0.1; $BELSO_HALO; };
    recursion yes;
    allow-recursion { 127.0.0.1; $BELSO_HALO; };
    forwarders { 8.8.8.8; 8.8.4.4; };
    dnssec-validation auto;
};
VEGE2

# A zóna bejegyzése
cat > /etc/bind/named.conf.local <<VEGE2
zone "$TARTOMANY" {
    type master;
    file "/etc/bind/db.$TARTOMANY";
};
VEGE2

# A zóna: SOA, NS, A rekordok, c) CNAME (alias): ftp, www, mail -> dc-server
# A sorozatszám (serial) a mai dátum + 01 - minden módosításkor nőnie kell
cat > /etc/bind/db.$TARTOMANY <<VEGE2
\$TTL 3600
@         IN SOA   $SZERVER.$TARTOMANY. admin.$TARTOMANY. ( $(date +%Y%m%d)01 3600 900 604800 3600 )
@         IN NS    $SZERVER.$TARTOMANY.
@         IN A     $SZERVER_IP
$SZERVER  IN A     $SZERVER_IP
$KLIENS   IN A     $KLIENS_IP
ftp       IN CNAME $SZERVER
www       IN CNAME $SZERVER
mail      IN CNAME $SZERVER
VEGE2

named-checkconf && named-checkzone $TARTOMANY /etc/bind/db.$TARTOMANY
systemctl restart named

# A szerver maga is ezt a DNS-t használja (a feladatban: 127.0.0.1), keresési tartomány: szk26.hu
sed -i 's/addresses: \[8\.8\.8\.8\]/addresses: [127.0.0.1]/' /etc/netplan/01-vizsga.yaml
grep -q 'search:' /etc/netplan/01-vizsga.yaml || sed -i "s/^\( *\)addresses: \[127\.0\.0\.1\]/&\n\1search: [$TARTOMANY]/" /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3
resolvectl revert "$(ip route show default | awk '{print $5; exit}')"   # a kézzel beírt DNS törlése: az erősebb, mint a netplan

# Ellenőrzés
ss -ulnp | grep ':53 '                             # named csak 127.0.0.1 és 172.16.20.1 (a 127.0.0.53/54 a gép saját feloldója)
dig +short @127.0.0.1 $SZERVER.$TARTOMANY          # 172.16.20.1
dig +short @$SZERVER_IP www.$TARTOMANY             # dc-server.szk26.hu. + 172.16.20.1
dig +short @$SZERVER_IP microsoft.com              # IP-címek: a továbbítón keresztül
dig +short @192.168.10.1 www.$TARTOMANY            # üres / timed out: a külső kártyán nem válaszol
resolvectl status | grep -E 'DNS Servers|DNS Domain' | head -3
getent hosts www.$TARTOMANY archive.ubuntu.com     # a gép saját névfeloldása is a bind9-en megy: mindkettőre jön cím
