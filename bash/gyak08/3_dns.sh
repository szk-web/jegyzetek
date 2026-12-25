#!/bin/bash
# 3_dns.sh - SZERVER: DNS (bind9): iroda.local és intranet.local zóna, fordított zóna. Újra is futtatható.

# ===== VÁLTOZÓK =====
SZERVER='dc-core-01.iroda.local'
TOVABBITO='8.8.8.8'                   # innen tudja a külső neveket
REVZONA='10.10.10.in-addr.arpa'       # a hálózat első 3 száma fordítva
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install bind9 bind9-utils bind9-dnsutils

# Beállítások: csak a saját gép és a közvetlenül kapcsolódó háló kérdezheti
cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    listen-on-v6 { none; };
    allow-query { 127.0.0.1; localnets; };
    allow-recursion { 127.0.0.1; localnets; };
    forwarders { $TOVABBITO; };
    dnssec-validation auto;
};
VEGE2

# A három zóna; mindegyik fájl eleje: SOA + NS (a sorozatszám dátum + idő, így minden futáskor nő)
: > /etc/bind/named.conf.local
for z in iroda.local intranet.local $REVZONA; do
    printf 'zone "%s" { type master; file "/etc/bind/db.%s"; };\n' $z $z >> /etc/bind/named.conf.local
    printf '$TTL 3600\n@ IN SOA %s. admin.iroda.local. ( %s 3600 900 604800 3600 )\n@ IN NS %s.\n' $SZERVER $(date +%y%m%d%H%M) $SZERVER > /etc/bind/db.$z
done

# Rekordok
cat >> /etc/bind/db.iroda.local <<'VEGE2'
dc-core-01  IN A  10.10.10.1
admin-pc    IN A  10.10.10.10
VEGE2
cat >> /etc/bind/db.intranet.local <<'VEGE2'
portal      IN A  10.10.10.50
wiki        IN A  10.10.10.51
VEGE2
cat >> /etc/bind/db.$REVZONA <<'VEGE2'
1   IN PTR  dc-core-01.iroda.local.
10  IN PTR  admin-pc.iroda.local.
50  IN PTR  portal.intranet.local.
51  IN PTR  wiki.intranet.local.
VEGE2
named-checkconf
for z in iroda.local intranet.local $REVZONA; do named-checkzone $z /etc/bind/db.$z; done
systemctl restart named

# A szerver is a saját DNS-ét használja
sed -i 's/addresses: \[8.8.8.8\]/addresses: [127.0.0.1]/; s/search: .*/search: [iroda.local, intranet.local]/' /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3

echo '== ELLENŐRZÉS =='
systemctl is-active named
for n in dc-core-01.iroda.local admin-pc.iroda.local portal.intranet.local wiki.intranet.local; do echo "$n -> $(dig +short @127.0.0.1 $n)"; done
echo "10.10.10.1 -> $(dig +short @127.0.0.1 -x 10.10.10.1)"
echo "ubuntu.com -> $(dig +short @127.0.0.1 ubuntu.com | grep -v ';;' | head -1)"
resolvectl dns                        # 127.0.0.1
