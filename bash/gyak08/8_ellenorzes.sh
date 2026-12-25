#!/bin/bash
# 8_ellenorzes.sh - KLIENS: DNS, tűzfal, távoli elérés próbája OK / HIBA sorokkal

# ===== VÁLTOZÓK =====
SZERVER='10.10.10.1'
NEVEK='dc-core-01.iroda.local portal.intranet.local wiki.intranet.local'
NYITVA='22 53'                        # ezeknek a portoknak elérhetőnek kell lenniük
ZARVA='80 445'                        # ezeknek nem
# ====================

jo()  { [ "$1" = 0 ] && echo "OK    $2" || echo "HIBA  $2"; }
nem() { [ "$1" != 0 ] && echo "OK    $2" || echo "HIBA  $2"; }
port() { timeout 4 bash -c "</dev/tcp/$SZERVER/$1" 2>/dev/null; }

ping -c 1 -W 2 $SZERVER >/dev/null; jo $? "ping $SZERVER"
ping -c 1 -W 2 8.8.8.8 >/dev/null;  jo $? 'internet'
for n in $NEVEK; do C=$(getent ahostsv4 $n | awk '{print $1; exit}'); [ -n "$C" ]; jo $? "DNS: $n -> $C"; done
for p in $NYITVA; do port $p; jo $? "port nyitva: $p"; done
for p in $ZARVA; do port $p; nem $? "port zárva: $p"; done
runuser -u "$SUDO_USER" -- ssh -o BatchMode=yes vizsga@dc-core-01.iroda.local true; jo $? 'belépés kulccsal, jelszó nélkül'
