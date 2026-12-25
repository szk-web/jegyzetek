#!/bin/bash
# 5_tuzfal.sh - SZERVER: tűzfal (ufw). UTOLJÁRA futtasd, amikor már minden szolgáltatás kész. Újra is futtatható: mindig elölről építi fel.
# ===== VÁLTOZÓK =====
# soronként egy engedély:  port/protokoll | honnan     ('honnan' nélkül: bárhonnan) - minden más bejövő tiltva
# portok: 22/tcp SSH · 53 DNS · 67/udp DHCP · 80/tcp web · 443/tcp https · 445/tcp megosztás · 123/udp idő · 21/tcp + 50000:50100/tcp FTP
ENGEDELY='22/tcp | 10.10.10.0/24
53 | 10.10.10.0/24'
#PING_CSAK='192.168.50.0/24'          # ha pingelni csak erről a hálóról lehet
#PING_TILTAS='igen'                   # ha a gép senkinek ne válaszoljon pingre
#KIFELE_TILTVA='25/tcp 23/tcp'        # ha a gépről KIFELÉ tiltani kell portokat
#NAPLO='igen'                         # ha naplózni kell az eldobott csomagokat
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés, tiszta lap; --force: nem kérdez
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
APT='apt-get -y -q -o DPkg::Lock::Timeout=600'
$APT update
$APT install ufw
ufw --force reset >/dev/null
[ -f /root/ufw-before.rules ] || cp /etc/ufw/before.rules /root/ufw-before.rules
cp /root/ufw-before.rules /etc/ufw/before.rules
ufw default deny incoming
ufw default allow outgoing
# [ENGEDELY] Engedélyek
while IFS='|' read -r P H; do
    P=$(echo $P); H=$(echo $H); [ -z "$P" ] && continue
    PORT=${P%/*}; [[ $P == */* ]] && PR="proto ${P#*/}" || PR=''
    ufw allow from ${H:-any} to any port $PORT $PR
done <<< "$ENGEDELY"
# [-] Az SSH-portot sosem zárjuk ki (különben megszakadna a kapcsolat), a NAT forgalmát átengedjük
for p in $(sshd -T | awk '/^port / {print $2}'); do
    echo "$ENGEDELY" | grep -q "^ *$p\b" || { echo "Az SSH ($p) hiányzott a listából - engedélyezem"; ufw allow $p/tcp; }
done
KULSO=$(ip route show default | awk '{print $5; exit}')
if [ -f /etc/nftables.d/nat.conf ]; then
    for k in $(ip -o link show | awk -F': ' '{sub(/@.*/,"",$2); print $2}' | grep '^e' | grep -vx "$KULSO"); do ufw route allow in on $k out on $KULSO; done
    grep -q dnat /etc/nftables.d/nat.conf && ufw route allow in on $KULSO to any port "$(grep -oP 'dnat to [^:]+:\K\d+' /etc/nftables.d/nat.conf)" proto tcp
fi
# [PING_CSAK PING_TILTAS] Ping
R='-A ufw-before-input -p icmp --icmp-type echo-request -j'
[ -n "$PING_CSAK" ]   && sed -i "s|^$R ACCEPT|-A ufw-before-input -s $PING_CSAK -p icmp --icmp-type echo-request -j ACCEPT|" /etc/ufw/before.rules
[ -n "$PING_TILTAS" ] && sed -i "s|^$R ACCEPT|$R DROP|" /etc/ufw/before.rules
# [KIFELE_TILTVA] Kimenő tiltás
for p in $KIFELE_TILTVA; do ufw deny out $p; done
# [NAPLO]
[ -n "$NAPLO" ] && ufw logging on
ufw --force enable
[ -f /etc/nftables.conf ] && grep -q nftables.d /etc/nftables.conf && nft -f /etc/nftables.conf
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
ufw status verbose | grep -v '(v6)'
grep echo-request /etc/ufw/before.rules | head -1
