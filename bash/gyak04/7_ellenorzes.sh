#!/bin/bash
# 7_ellenorzes.sh - SZERVER: DHCP-bérlet, kvóta, belépési idő tiltása, jelszó nem módosítható, 4 számjegyű jelszó
# A belépési időt átmenetileg éjszakára állítja, kipróbálja, majd visszaállítja.

# ===== VÁLTOZÓK =====
FELH='dolgos.marton'
JELSZO='Vizsga2019'
JO_IDO='Wk0600-2100'
PROBA_IDO='Wk0100-0200'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
command -v sshpass >/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install sshpass
SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
belep() { sshpass -p "$JELSZO" ssh $SSHO "$1@127.0.0.1" 'date "+bent: %A %H:%M"' 2>/dev/null || echo 'NEM léphet be'; }

echo '== DHCP-bérletek =='
awk '/^lease/{ip=$2} /binding state active/{a=1} /client-hostname/{h=$2} /^}/{if(a)print ip,h; a=0; h=""}' /var/lib/dhcp/dhcpd.leases | tr -d '";' | sort -u
echo '== Kvóta =='
repquota -v -s /mnt/E 2>&1 | grep -E 'hard|dolgos|szorgos'
echo '== Belépési idő =='
echo "szabály $JO_IDO, most $(date +%H:%M): $(belep $FELH)"
sed -i "s/;$JO_IDO/;$PROBA_IDO/" /etc/security/time.conf
echo "próbaszabály $PROBA_IDO: $(belep $FELH)"
sed -i "s/;$PROBA_IDO/;$JO_IDO/" /etc/security/time.conf
grep -v '^#' /etc/security/time.conf | grep .      # visszaállítva: Wk0600-2100
echo '== A dolgozó nem módosíthatja a jelszavát =='
printf "$JELSZO\nMasik2020\nMasik2020\n" | su $FELH -c passwd 2>&1 | grep -E 'longer|unchanged|success'   # ... wait longer ... = helyes
echo '== 4 számjegyű jelszó elég (próbafelhasználóval) =='
useradd -m proba && echo "proba:$JELSZO" | chpasswd
printf "$JELSZO\n1234\n1234\n" | su proba -c passwd 2>&1 | grep -E 'shorter|unchanged|success'        # password updated successfully
userdel -r proba 2>/dev/null
