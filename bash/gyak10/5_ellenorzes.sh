#!/bin/bash
# 5_ellenorzes.sh - SZERVER: jogok, öröklődés, riport, kliens fájlja OK / HIBA sorokkal

# ===== VÁLTOZÓK =====
MAPPA='/srv/Projektek'
TELJES='vezeto1'
TAG='fejleszto1'
MASIK_TAG='tesztelo1'
KLIENS='kliens-dev-01.prod.local'
# ====================

jo()  { [ "$1" = 0 ] && echo "OK    $2" || echo "HIBA  $2"; }
nem() { [ "$1" != 0 ] && echo "OK    $2" || echo "HIBA  $2"; }
mint() { runuser -u "$1" -- bash -c "$2" >/dev/null 2>&1; }       # parancs egy másik felhasználó nevében

echo '== ELLENŐRZÉS =='
mint nobody "ls '$MAPPA'";                              nem $? 'kívülálló (nem csoporttag) nem látja a mappát'
mint $TAG "echo uj > '$MAPPA/proba.txt'";               jo $? "$TAG létrehozhat fájlt"
mint $MASIK_TAG "echo mod >> '$MAPPA/proba.txt'";       jo $? "$MASIK_TAG módosíthatja $TAG fájlját (öröklődő jog)"
mint $MASIK_TAG "chmod 777 '$MAPPA'";                   nem $? "$MASIK_TAG a mappa jogait nem állíthatja (Modify)"
mint $TELJES "chmod g+rwx '$MAPPA'";                    jo $? "$TELJES a mappa jogait is állíthatja (FullControl)"
mint $MASIK_TAG "rm -f '$MAPPA/proba.txt'";             jo $? "$MASIK_TAG törölheti"
getfacl -cp "$MAPPA/adat_1.txt" | grep -q "user:$TELJES:rw"; jo $? "az adat_1.txt örökölte $TELJES jogát"
[ "$(ls "$MAPPA"/adat_*.txt | wc -l)" = 10 ];           jo $? '10 tesztfájl megvan'
[ -s "$MAPPA/aktiv_felhasznalok.csv" ];                 jo $? 'riport: aktiv_felhasznalok.csv'
[ -s "$MAPPA/leallt_szolgaltatasok.txt" ];              jo $? 'riport: leallt_szolgaltatasok.txt'
grep -q '^0 7 \* \* \* root' /etc/cron.d/napi_riport;   jo $? 'ütemezve: minden nap 07:00, root'
[ -s "$MAPPA/kliens_folyamatok.txt" ];                  jo $? 'a kliens folyamatlistája megérkezett'
mint $MASIK_TAG "test -r '$MAPPA/kliens_folyamatok.txt' -a -w '$MAPPA/kliens_folyamatok.txt'"; jo $? "$MASIK_TAG ezt is módosíthatja (a megosztáson érkezett fájl is örökölt)"
C=$(dig +short @127.0.0.1 $KLIENS); ping -c 1 -W 2 "$C" >/dev/null; jo $? "$KLIENS -> $C elérhető"
timeout 4 bash -c "</dev/tcp/$C/22" 2>/dev/null;        jo $? 'a kliens SSH-ja a belső hálóról nyitva'
timeout 4 bash -c "</dev/tcp/$C/80" 2>/dev/null;        nem $? 'a kliens 80-as portja zárva'
ls -l "$MAPPA"
