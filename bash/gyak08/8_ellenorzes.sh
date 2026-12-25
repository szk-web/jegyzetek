#!/bin/bash
# 8_ellenorzes.sh - KLIENS: minden szolgáltatás próbája a kliensről, OK / HIBA sorokkal. Bármikor futtatható.
# ===== VÁLTOZÓK =====
SZERVER='10.10.10.1'                  # a szerver IP-címe
# csak azt kapcsold be, ami a feladatban van
#NAPLO='/root/ellenorzes.txt'         # ha az eredményt fájlba is kell menteni
NEVEK='dc-core-01.iroda.local admin-pc.iroda.local portal.intranet.local wiki.intranet.local' # ha van DNS - ezeknek a neveknek fel kell oldódniuk
#WEB='http://www.ceg.local http://intranet.ceg.local:8080' # ha van web - ezeknek az oldalaknak be kell jönniük
#WEB_TILTVA='http://192.168.50.1'     # ha egy oldalnak NEM szabad bejönnie
#IRHAT='kiss.anna:Ceg2026!:Kozos'     # ha van megosztás - felhasználó:jelszó:megosztás (soronként több is) - ennek írnia KELL
#CSAK_OLVASHAT='toth.cili:Ceg2026!:Archiv' # - ennek olvasnia kell, írnia NEM szabad
#NEM_LEPHET_BE='toth.cili:Ceg2026!:Penzugy$' # - ennek be se szabad jutnia
#FTP='kiss.anna:Ceg2026!:21'          # ha van FTP - felhasználó:jelszó:port (névtelen: anonymous::21)
PORT_NYITVA='22 53'                   # ha van tűzfal - ezeknek a portoknak elérhetőnek kell lenniük
PORT_ZARVA='80 445'                   # - ezeknek nem
#IDO='igen'                           # ha a kliens a szervertől veszi az időt
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
APT='apt-get -y -q -o DPkg::Lock::Timeout=600'
$APT update
$APT install smbclient curl
[ -n "$NAPLO" ] && exec > >(tee "$NAPLO") 2>&1
jo() { if [ "$1" = 0 ]; then echo "OK    $2"; else echo "HIBA  $2"; fi; }
nem() { if [ "$1" != 0 ]; then echo "OK    $2"; else echo "HIBA  $2"; fi; }
echo "== ELLENŐRZÉS: $(hostname) -> $SZERVER, $(date '+%F %T') =="
ping -c 1 -W 2 "$SZERVER" >/dev/null; jo $? "ping $SZERVER"
ping -c 1 -W 2 8.8.8.8 >/dev/null; jo $? 'internet (ping 8.8.8.8)'
# [NEVEK]
for n in $NEVEK; do A=$(getent ahostsv4 "$n" | awk '{print $1; exit}'); [ -n "$A" ]; jo $? "DNS: $n -> $A"; done
# [WEB WEB_TILTVA]
for w in $WEB; do curl -skf -m 10 -o /dev/null "$w"; jo $? "web: $w"; done
for w in $WEB_TILTVA; do curl -skf -m 10 -o /dev/null "$w"; nem $? "web tiltva: $w"; done
# [IRHAT CSAK_OLVASHAT NEM_LEPHET_BE] Megosztások: próbafájl feltöltése, törlése
echo proba > /tmp/proba.txt
smb() { smbclient "//$SZERVER/$3" -U "$1%$2" -c "$4" >/dev/null 2>&1; }
while IFS=: read -r f j m; do [ -z "$f" ] && continue; smb "$f" "$j" "$m" "put /tmp/proba.txt proba-$f.txt; del proba-$f.txt"; jo $? "$f írhatja: $m"; done <<< "$IRHAT"
while IFS=: read -r f j m; do [ -z "$f" ] && continue; smb "$f" "$j" "$m" 'ls'; jo $? "$f olvashatja: $m"; smb "$f" "$j" "$m" "put /tmp/proba.txt proba-$f.txt"; nem $? "$f NEM írhatja: $m"; done <<< "$CSAK_OLVASHAT"
while IFS=: read -r f j m; do [ -z "$f" ] && continue; smb "$f" "$j" "$m" 'ls'; nem $? "$f NEM léphet be: $m"; done <<< "$NEM_LEPHET_BE"
# [FTP]
while IFS=: read -r f j p; do [ -z "$f" ] && continue; curl -sS -m 20 --list-only -u "$f:$j" "ftp://$SZERVER:${p:-21}/" >/dev/null 2>&1; jo $? "FTP: $f, ${p:-21}-es port"; done <<< "$FTP"
# [PORT_NYITVA PORT_ZARVA]
for p in $PORT_NYITVA; do timeout 4 bash -c "</dev/tcp/$SZERVER/$p" 2>/dev/null; jo $? "port nyitva: $p"; done
for p in $PORT_ZARVA; do timeout 4 bash -c "</dev/tcp/$SZERVER/$p" 2>/dev/null; nem $? "port zárva: $p"; done
# [IDO]
[ -n "$IDO" ] && { chronyc -n sources | grep -q "^\^\* $SZERVER"; jo $? "idő a szervertől ($SZERVER)"; }
true
