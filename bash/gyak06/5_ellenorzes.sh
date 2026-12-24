#!/bin/bash
# 5_ellenorzes.sh - SZERVER: bérlet, felhasználók, kötelező jelszócsere, fájlok jogai

echo '== DHCP-bérlet =='
awk '/^lease/{ip=$2} /client-hostname/{h[ip]=$2} END{for(i in h) print i, h[i]}' /var/lib/dhcp/dhcpd.leases | tr -d '";' | sort   # 172.16.10.100 kliens-01
echo '== Kinek kell még jelszót cserélnie? =='
for f in $(getent group oktatas | cut -d: -f4 | tr ',' ' '); do echo "$f: $(chage -l $f | head -1 | cut -d: -f2)"; done   # diak01 már cserélt, diak02-05: must be changed
echo '== Jogok a kiszolgálón (a felhasználók nevében) =='
for f in tanar01 diak02; do
    runuser -u $f -- cat /srv/Tananyagok/olvassel.txt >/dev/null 2>&1 && O=olvas || O='NEM olvas'
    runuser -u $f -- touch /srv/Tananyagok/proba_$f 2>/dev/null && I=ír || I='NEM ír'
    echo "$f: $O, $I"                               # tanar01: olvas, ír · diak02: olvas, NEM ír
done
rm -f /srv/Tananyagok/proba_*
ls -l /srv/Tananyagok
echo '== Szolgáltatások =='
systemctl is-active named isc-dhcp-server smbd ssh
