#!/bin/bash
# 9_ellenorzes.sh - SZERVER: DHCP-bérlet, kvóta, tűzfal, belépési idő tiltása, jelszószabályok, zárolás, számológép
# A belépési időt átmenetileg éjszakára állítja, kipróbálja, majd visszaállítja. A próbafelhasználókat a végén törli.

# ===== VÁLTOZÓK =====
FELH='nagy.peter'                    # Marketing (nála nincs zárolás, így próbálgatható)
JELSZO='A123456a@'
JO_IDO='Wk0800-2200'
PROBA_IDO='Wk0100-0200'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
command -v sshpass >/dev/null || apt-get -y -q -o DPkg::Lock::Timeout=300 install sshpass
SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
belep()  { sshpass -p "$JELSZO" ssh $SSHO "$1@127.0.0.1" 'date "+bent: %A %H:%M"' 2>/dev/null || echo 'NEM léphet be'; }
probal() { echo "$2" | su nobody -s /bin/bash -c "su $1 -c 'echo bent'" 2>/dev/null || echo 'NEM léphet be'; }   # név, jelszó (su-val, SSH nélkül)
csere()  { printf "$2\n$3\n$3\n" | su "$1" -c passwd 2>&1 | grep -E 'longer|shorter|classes|success' | head -1 | sed 's/.*password: //'; }   # név, régi, új

echo '== DHCP-bérletek =='
awk '/^lease/{ip=$2} /binding state active/{a=1} /client-hostname/{h=$2} /^}/{if(a)print ip,h; a=0; h=""}' /var/lib/dhcp/dhcpd.leases | tr -d '";' | sort -u
echo '== Kvóta =='
repquota -v -s /mnt/E 2>&1 | grep -E 'hard|kiss|nagy|kovacs'
echo '== Tűzfal =='
ufw status | head -1                               # Status: active
echo '== Belépési idő =='
echo "szabály $JO_IDO, most $(date +%H:%M): $(belep $FELH)"
sed -i "s/;$JO_IDO/;$PROBA_IDO/" /etc/security/time.conf
echo "próbaszabály $PROBA_IDO: $(belep $FELH)"
sed -i "s/;$PROBA_IDO/;$JO_IDO/" /etc/security/time.conf
grep -v '^#' /etc/security/time.conf | grep .      # visszaállítva: Wk0800-2200

echo '== A dolgozó nem módosíthatja a jelszavát =='
csere $FELH "$JELSZO" 'Masik2026@'                 # ... wait longer ... = helyes

echo '== Jelszószabályok (próbafelhasználókkal) =='
useradd -m proba1 && echo "proba1:$JELSZO" | chpasswd                 # nem Sales
useradd -m -g g_sales proba2 && echo "proba2:$JELSZO" | chpasswd      # Sales
echo "nem Sales, 5 számjegy:       $(csere proba1 "$JELSZO" 73915)"       # success
echo "nem Sales, 4 számjegy:       $(csere proba1 73915 7391)"            # shorter
echo "Sales, 5 számjegy:           $(csere proba2 "$JELSZO" 73915)"       # shorter
echo "Sales, 9 betű (1 fajta):     $(csere proba2 "$JELSZO" kutyahaza)"   # classes
echo "Sales, Kutyahaz7 (3 fajta):  $(csere proba2 "$JELSZO" Kutyahaz7)"   # success

echo '== Zárolás: 5 rossz jelszó után 30 percre (csak Sales) =='
for i in 1 2 3 4 5; do probal proba2 rossz >/dev/null; probal proba1 rossz >/dev/null; done
echo "Sales jó jelszóval:          $(probal proba2 Kutyahaz7 | tr '\n' ' ')"   # account is locked ... NEM léphet be
echo "nem Sales jó jelszóval:      $(probal proba1 73915)"                 # bent
faillock --user proba2 | grep -c ' V$'              # 5 rossz próbálkozás
faillock --user proba2 --reset                     # feloldás kézzel (rendszergazda)
echo "feloldás után:               $(probal proba2 Kutyahaz7)"             # bent
pkill -u proba1; pkill -u proba2; sleep 1
userdel -r proba1 2>/dev/null; userdel -r proba2 2>/dev/null

echo '== Számológép (a marketinges asztalán) =='
su - $FELH -c 'ls Desktop; echo "150*1.27" | $(sed -n "s/^Exec=//p" Desktop/szamologep.desktop)'    # 190.50
