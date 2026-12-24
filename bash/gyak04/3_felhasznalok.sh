#!/bin/bash
# 3_felhasznalok.sh - SZERVER: biztosito + uzletkotok csoport, dolgozók, jelszó nem módosítható és nem jár le,
# belépés hétköznap 6-21, jelszóházirend: min. 4 karakter, csak szám is lehet
# A home mappák a HOME lemezen: /mnt/E/Biztosító/<felhasználó>

# ===== VÁLTOZÓK =====
JELSZO='Vizsga2019'
GYOKER='/mnt/E/Biztosító'            # a Biztosító OU-nak megfelelő mappa
OU='biztosito'                       # OU Linuxon nincs: csoport, mindenki tagja
CSOPORT='uzletkotok'
IDO='Wk0600-2100'                    # Wk = hétfő-péntek
MINHOSSZ=4
# bejelentkezési név : teljes név
DOLGOZOK='dolgos.marton:Dolgos Márton
szorgos.mariann:Szorgos Mariann'
# ====================

mkdir -p /root/pam-mentes "$GYOKER"
cp --update=none /etc/pam.d/sshd /etc/pam.d/login /etc/pam.d/common-password /etc/security/time.conf /root/pam-mentes/
chmod 711 "$GYOKER"                  # átléphetnek rajta, de nem látják, kiknek van mappája
groupadd -f $OU
groupadd -f $CSOPORT

NEVEK=''
while IFS=: read -r LOGIN TELJES; do
    id "$LOGIN" >/dev/null 2>&1 || useradd -m -d "$GYOKER/$LOGIN" -c "$TELJES" -s /bin/bash "$LOGIN"
    echo "$LOGIN:$JELSZO" | chpasswd
    usermod -aG $OU,$CSOPORT "$LOGIN"
    chmod 700 "$GYOKER/$LOGIN"       # csak a tulajdonosa látja
    # -m 99999: ennyi napig nem cserélheti a jelszavát (= nem módosítható) · -M -1: soha nem jár le
    chage -m 99999 -M -1 "$LOGIN"
    NEVEK="${NEVEK:+$NEVEK|}$LOGIN"
done <<< "$DOLGOZOK"

# Belépési idő: pam_time az SSH-nak és a konzolnak
for p in sshd login; do
    grep -q "^$p;\*;$NEVEK;" /etc/security/time.conf || echo "$p;*;$NEVEK;$IDO" >> /etc/security/time.conf
    grep -q '^account.*pam_time.so' /etc/pam.d/$p || \
        sed -i '/^@include common-account/i account    required     pam_time.so' /etc/pam.d/$p
done

# Jelszóházirend: az "obscure" (bonyolultság) helyett minlen=4
sed -i "s/pam_unix.so obscure/pam_unix.so minlen=$MINHOSSZ/" /etc/pam.d/common-password

# Ellenőrzés
getent group $OU $CSOPORT                          # mindkettőben: dolgos.marton,szorgos.mariann
getent passwd dolgos.marton szorgos.mariann        # teljes név, /mnt/E/Biztosító/...
chage -l dolgos.marton | grep -E 'expires|Minimum' # never · 99999
grep -v '^#' /etc/security/time.conf | grep .      # sshd;*;dolgos.marton|szorgos.mariann;Wk0600-2100 + login
grep '^password.*pam_unix' /etc/pam.d/common-password   # minlen=4
ls -l "$GYOKER"                                    # drwx------ dolgos.marton, szorgos.mariann
