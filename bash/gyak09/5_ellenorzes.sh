#!/bin/bash
# 5_ellenorzes.sh - SZERVER: bérletek, belépés tiltása kívülről, jelszószabály és zárolás próbája OK / HIBA sorokkal

# ===== VÁLTOZÓK =====
FELH='sec_admin'
JELSZO='SecAdmin2026!@'
HIBA=3                                # ennyi rossz jelszó után kell zárolnia
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 install sshpass
jo()  { [ "$1" = 0 ] && echo "OK    $2" || echo "HIBA  $2"; }
nem() { [ "$1" != 0 ] && echo "OK    $2" || echo "HIBA  $2"; }
be() { echo "$1" | runuser -u nobody -- su "$FELH" -c true >/dev/null 2>&1; }                  # belépési próba jelszóval
csere() { printf '%s\n%s\n%s\n' "$JELSZO" "$1" "$1" | su "$FELH" -c passwd >/dev/null 2>&1; }   # jelszócsere a felhasználó nevében
faillock --user "$FELH" --reset

echo '== ELLENŐRZÉS =='
echo '-- kiosztott címek:'
awk '/^lease/ {ip = $2} /client-hostname/ {print ip, $2}' /var/lib/dhcp/dhcpd.leases | sort -u
echo '-- próbák:'
KULSO_IP=$(ip -4 -o addr show "$(ip route show default | awk '{print $5; exit}')" | awk '{print $4; exit}' | cut -d/ -f1)
sshpass -p "$JELSZO" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o PubkeyAuthentication=no "$FELH@$KULSO_IP" true 2>/dev/null
nem $? "$FELH kívülről ($KULSO_IP) NEM léphet be"
csere 'Rovid1!';      nem $? 'túl rövid jelszót nem fogad el'
csere 'csakkisbetu';  nem $? 'egyszerű jelszót nem fogad el'
csere "$JELSZO";      nem $? 'a mostani jelszót nem fogadja el újra'
be "$JELSZO";         jo $? 'jó jelszóval beléphet'
for i in $(seq $HIBA); do be rossz; done
be "$JELSZO";         nem $? "$HIBA rossz jelszó után zárolva: a jó jelszó sem enged be"
faillock --user "$FELH"
faillock --user "$FELH" --reset
be "$JELSZO";         jo $? 'feloldás után (faillock --reset) újra beléphet'
