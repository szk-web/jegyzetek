#!/bin/bash
# 3_dns.sh - SZERVER: DNS (bind9): előre és fordított zóna, rekordok, továbbítók. Újra is futtatható (több tartományhoz többször).
# ===== VÁLTOZÓK =====
TARTOMANY='iroda.local'
# soronként név:IP - az ELSŐ sor maga a szerver (a fordított zóna is ebből készül)
GEPEK='dc-core-01:10.10.10.1
admin-pc:10.10.10.10'
TOVABBITO='8.8.8.8'                   # innen tudja a külső neveket (több is lehet szóközzel: '8.8.8.8 1.1.1.1')
#CSAK_INNEN='192.168.50.0/24'         # ha CSAK ez a háló kérdezheti a szervert (különben minden közvetlenül kapcsolódó háló)
#CNAMEK='www:ceg-srv
#intranet:ceg-srv'                    # ha alias (CNAME) kell - alias:melyik gépre mutat
#MX='10:posta'                        # ha levelezőszerver (MX) kell - prioritás:gépnév (a gép legyen a GEPEK között)
#IPV6='ceg-srv:fd00:50::1'            # ha IPv6-os (AAAA) rekord kell - név:IPv6-cím
MASIK_ZONA='intranet.local'           # ha MÁSODIK zóna (tartomány) is kell
MASIK_GEPEK='portal:10.10.10.50
wiki:10.10.10.51'                     # a második zóna rekordjai - soronként név:IP
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
APT='apt-get -y -q -o DPkg::Lock::Timeout=600'
$APT update
$APT install bind9 bind9-utils bind9-dnsutils
SRV=$(echo "$GEPEK" | head -1 | cut -d: -f1 | xargs)
SRV_IP=$(echo "$GEPEK" | head -1 | cut -d: -f2 | xargs)
# [TOVABBITO CSAK_INNEN] Beállítások: továbbítók, ki kérdezhet
cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    listen-on { any; };
    listen-on-v6 { none; };
    allow-query { 127.0.0.1; ${CSAK_INNEN:-localnets}; };
    recursion yes;
    allow-recursion { 127.0.0.1; ${CSAK_INNEN:-localnets}; };
    forwarders { $(for t in $TOVABBITO; do printf '%s; ' "$t"; done)};
    dnssec-validation auto;
};
VEGE2
# [TARTOMANY] Zónafájl eleje: SOA + NS; a sorozatszám minden futáskor nő
zona() {   # zona <zónanév>
    local F=/etc/bind/db.$1 REGI UJ
    REGI=$(grep -oE '[0-9]{10}' "$F" 2>/dev/null | head -1); UJ=$(date +%Y%m%d)01
    [ -n "$REGI" ] && [ "$REGI" -ge "$UJ" ] && UJ=$((REGI + 1))
    sed -i "/^zone \"$1\"/,/^};/d" /etc/bind/named.conf.local
    printf 'zone "%s" {\n    type master;\n    file "%s";\n};\n' "$1" "$F" >> /etc/bind/named.conf.local
    printf '$TTL 3600\n@ IN SOA %s.%s. admin.%s. ( %s 3600 900 604800 3600 )\n@ IN NS %s.%s.\n' $SRV $TARTOMANY $TARTOMANY $UJ $SRV $TARTOMANY > "$F"
}
# [GEPEK] Előre zóna (név -> IP) és fordított zóna (IP -> név)
rekordok() {   # rekordok <zóna> <név:IP lista>
    local N IP R
    while IFS=: read -r N IP; do
        N=$(echo $N); IP=$(echo $IP); [ -z "$N" ] && continue
        echo "$N IN A $IP" >> "/etc/bind/db.$1"
        R=$(echo $IP | awk -F. '{print $3"."$2"."$1}').in-addr.arpa
        [[ " $KESZ " == *" $R "* ]] || { zona "$R"; KESZ+=" $R"; }
        echo "${IP##*.} IN PTR $N.$1." >> "/etc/bind/db.$R"
    done <<< "$2"
}
KESZ=''; Z=/etc/bind/db.$TARTOMANY
zona "$TARTOMANY"
echo "@ IN A $SRV_IP" >> $Z
rekordok "$TARTOMANY" "$GEPEK"
# [CNAMEK] Alias nevek
while IFS=: read -r A N; do [ -n "$A" ] && echo "$A IN CNAME $N" >> $Z; done <<< "$CNAMEK"
# [MX] Levelezőszerver
[ -n "$MX" ] && echo "@ IN MX ${MX%%:*} ${MX#*:}" >> $Z
# [IPV6] IPv6-cím
[ -n "$IPV6" ] && echo "${IPV6%%:*} IN AAAA ${IPV6#*:}" >> $Z
# [MASIK_ZONA MASIK_GEPEK] Második zóna
if [ -n "$MASIK_ZONA" ]; then zona "$MASIK_ZONA"; rekordok "$MASIK_ZONA" "$MASIK_GEPEK"; fi
# [-] Ellenőrzés, indítás; a szerver is a saját DNS-ét használja
named-checkconf && for z in $(grep -oP '^zone "\K[^"]+' /etc/bind/named.conf.local); do named-checkzone "$z" "/etc/bind/db.$z"; done
systemctl restart named
K=$(ip route show default | awk '{print $5; exit}')
N=/etc/netplan/01-vizsga.yaml
if [ -f $N ]; then
    sed -i '/^ *search:/d; /use-dns:/d' $N
    if grep -q 'nameservers:' $N; then sed -i '0,/addresses: \[[^/]*\]$/ s/^\( *\)addresses: \[[^/]*\]$/\1addresses: [127.0.0.1]\n\1search: ['"$TARTOMANY${MASIK_ZONA:+, $MASIK_ZONA}"']/' $N
    else sed -i "s/dhcp4-overrides:.*/dhcp4-overrides: {use-dns: false}\n      nameservers:\n        addresses: [127.0.0.1]\n        search: [$TARTOMANY${MASIK_ZONA:+, $MASIK_ZONA}]/" $N; fi
    netplan apply; sleep 3; resolvectl revert "$K"
fi
echo '== ELLENŐRZÉS =='
systemctl is-active named
echo "$GEPEK" | while IFS=: read -r n ip; do echo "$n -> $(dig +short @127.0.0.1 "$n.$TARTOMANY") -> $(dig +short @127.0.0.1 -x $ip)"; done
echo "$MASIK_GEPEK" | while IFS=: read -r n ip; do [ -n "$n" ] && echo "$n.$MASIK_ZONA -> $(dig +short @127.0.0.1 "$n.$MASIK_ZONA")"; done
echo "$CNAMEK" | cut -d: -f1 | while read -r a; do [ -n "$a" ] && echo "$a -> $(dig +short @127.0.0.1 "$a.$TARTOMANY" | xargs)"; done
[ -n "$MX" ] && echo "MX: $(dig +short @127.0.0.1 MX "$TARTOMANY")"
[ -n "$IPV6" ] && echo "AAAA: $(dig +short @127.0.0.1 AAAA "${IPV6%%:*}.$TARTOMANY")"
echo "külső név (ubuntu.com): $(dig +short +time=3 +tries=1 @127.0.0.1 ubuntu.com | grep -v ";;" | head -1)"
resolvectl dns "$K"                   # 127.0.0.1
