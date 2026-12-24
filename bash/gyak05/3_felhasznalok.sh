#!/bin/bash
# 3_felhasznalok.sh - SZERVER: g_sales, g_marketing, g_hr csoport, dolgozók, belépés hétköznap 8-22,
# jelszó: mindenkinek min. 5 karakter; Sales: min. 8 karakter, 3 karakterfajta, 5 hiba után 30 perc zárolás
# OU helyett: biztosito csoport (mindenki), osztályonként G_ csoport. Home: /mnt/E/Biztosító/<Osztály>/<név>

# ===== VÁLTOZÓK =====
JELSZO='A123456a@'
GYOKER='/mnt/E/Biztosító'
OU='biztosito'
IDO='Wk0800-2200'                    # Wk = hétfő-péntek
MINHOSSZ=5                           # mindenkinek
SZIGORU='g_sales'                    # erre a csoportra külön, szigorúbb szabály (a Windowsos PSO)
SZIGORU_HOSSZ=8
SZIGORU_FAJTA=3                      # kisbetű / nagybetű / szám / írásjel közül legalább ennyi
HIBA=5
ZAROLAS_MP=1800                      # 30 perc (másodpercben)
# bejelentkezési név : teljes név : osztály
DOLGOZOK='kiss.attila:Kiss Attila:Sales
nagy.peter:Nagy Péter:Marketing
kovacs.eva:Kovács Éva:HR'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install libpam-pwquality

# PAM-mentés (vissza: sudo sh -c "cp /root/pam-mentes/common-* /etc/pam.d/"), mappák, csoportok
mkdir -p /root/pam-mentes "$GYOKER"
cp --update=none /etc/pam.d/sshd /etc/pam.d/login /etc/pam.d/common-* /etc/security/time.conf /root/pam-mentes/
chmod 711 "$GYOKER"
groupadd -f $OU

# Jelszószabályok: aki NEM tagja a szigorú csoportnak, annál a pwquality sort átugorja (success=1)
cat > /etc/pam.d/common-password <<VEGE2
# mindenkinek min. $MINHOSSZ karakter (pam_unix minlen); $SZIGORU: min. $SZIGORU_HOSSZ karakter, $SZIGORU_FAJTA karakterfajta (pam_pwquality)
password [success=1 default=ignore] pam_succeed_if.so quiet user notingroup $SZIGORU
password requisite                  pam_pwquality.so retry=1 minlen=$SZIGORU_HOSSZ minclass=$SZIGORU_FAJTA dictcheck=0
password [success=1 default=ignore] pam_unix.so minlen=$MINHOSSZ try_first_pass yescrypt
password requisite                  pam_deny.so
password required                   pam_permit.so
VEGE2

# Zárolás a megadott számú rossz jelszó után, csak a szigorú csoportnak (a többieknél a pam_faillock sorokat átugorja)
cat > /etc/security/faillock.conf <<VEGE2
deny = $HIBA
unlock_time = $ZAROLAS_MP
fail_interval = $ZAROLAS_MP
VEGE2
cat > /etc/pam.d/common-auth <<VEGE2
auth [success=1 default=ignore] pam_succeed_if.so quiet user notingroup $SZIGORU
auth requisite                  pam_faillock.so preauth
auth [success=3 default=ignore] pam_unix.so nullok try_first_pass
auth [success=1 default=ignore] pam_succeed_if.so quiet user notingroup $SZIGORU
auth [default=die]              pam_faillock.so authfail
auth requisite                  pam_deny.so
auth required                   pam_permit.so
auth optional                   pam_cap.so
VEGE2
grep -q pam_faillock /etc/pam.d/common-account || echo 'account required pam_faillock.so' >> /etc/pam.d/common-account

# Dolgozók
NEVEK=''
while IFS=: read -r LOGIN TELJES OSZTALY; do
    CS="g_${OSZTALY,,}"              # Sales -> g_sales
    groupadd -f "$CS"
    mkdir -p "$GYOKER/$OSZTALY"; chmod 711 "$GYOKER/$OSZTALY"
    # -g: az osztály csoportja az elsődleges csoport (a Sales böngészés-tiltás ez alapján ismeri fel)
    id "$LOGIN" >/dev/null 2>&1 || useradd -m -d "$GYOKER/$OSZTALY/$LOGIN" -g "$CS" -G $OU -c "$TELJES" -s /bin/bash "$LOGIN"
    echo "$LOGIN:$JELSZO" | chpasswd
    chmod 700 "$GYOKER/$OSZTALY/$LOGIN"
    chage -m 99999 -M -1 "$LOGIN"    # jelszó nem módosítható, nem jár le
    NEVEK="${NEVEK:+$NEVEK|}$LOGIN"
done <<< "$DOLGOZOK"

# Belépési idő (pam_time) az SSH-nak és a konzolnak
for p in sshd login; do
    grep -q "^$p;\*;$NEVEK;" /etc/security/time.conf || echo "$p;*;$NEVEK;$IDO" >> /etc/security/time.conf
    grep -q '^account.*pam_time.so' /etc/pam.d/$p || \
        sed -i '/^@include common-account/i account    required     pam_time.so' /etc/pam.d/$p
done

# Ellenőrzés
getent group $OU g_sales g_marketing g_hr
getent passwd kiss.attila nagy.peter kovacs.eva    # teljes név, /mnt/E/Biztosító/<Osztály>/...
for f in kiss.attila nagy.peter kovacs.eva; do id $f; done
chage -l kiss.attila | grep -E 'Password expires|Minimum'
grep -v '^#' /etc/security/time.conf | grep .      # Wk0800-2200
grep -v '^#' /etc/pam.d/common-password | grep .
cat /etc/security/faillock.conf /etc/pam.d/common-auth
