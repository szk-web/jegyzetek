#!/bin/bash
# 9_ellenorzes.sh - SZERVER: diak1 zárolása és feloldása (3.1 d), diak2 belépési ideje: tiltás bizonyítása (3.1 c)
# A belépési időt átmenetileg éjszakára (1-2 óra) állítja, kipróbálja, majd visszaállítja - így munkaidőben is látszik a tiltás.

# ===== VÁLTOZÓK =====
JELSZO='Password123'
JO_IDO='Wk0800-1500'
PROBA_IDO='Wk0100-0200'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
command -v sshpass >/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install sshpass
SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
belep() { sshpass -p "$JELSZO" ssh $SSHO "$1@127.0.0.1" 'date "+bent: %A %H:%M"' 2>/dev/null || echo 'NEM léphet be'; }

echo '== diak1: a rossz próbálkozások (3 sor, honnan) =='
faillock --user diak1
echo "== diak1 most: $(belep diak1)"
faillock --user diak1 --reset
echo "== diak1 feloldás után: $(belep diak1)"

echo "== diak2, szabály $JO_IDO, most $(date +%H:%M): $(belep diak2)"
sed -i "s/;diak2;$JO_IDO/;diak2;$PROBA_IDO/" /etc/security/time.conf
echo "== diak2, próbaszabály $PROBA_IDO: $(belep diak2)"
sed -i "s/;diak2;$PROBA_IDO/;diak2;$JO_IDO/" /etc/security/time.conf
grep diak2 /etc/security/time.conf                 # visszaállítva: Wk0800-1500

echo '== a naplóban =='
journalctl -t sshd -t sshd-session --since '-15 min' --no-pager | grep -E 'faillock|PAM account' | tail -5
