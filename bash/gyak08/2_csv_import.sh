#!/bin/bash
# 2_csv_import.sh - SZERVER: csoportok, felhasználók, jelszavak. Újra is futtatható.
# ===== VÁLTOZÓK =====
# soronként egy csoport:  csoport: a tagjai szóközzel (egy ember több csoportban is lehet; tag nélkül is jó)
CSOPORTOK=''
JELSZO='Iroda2026!'                   # mindenki jelszava
# "KINEK" alább: felhasználók vagy csoportok szóközzel, vagy: mindenki
#HOME_GYOKER='/mnt/F/home'            # ha a home mappák máshová kellenek (külön lemezre)
#SORSZAMOZOTT='g_diakok:diak:01-20'   # ha sorszámozott felhasználók kellenek - csoport:előtag:tól-ig (diak01 ... diak20)
CSV_FAJL='/root/dolgozok.csv'         # ha a felhasználók CSV-fájlból jönnek (a CSOPORTOK ekkor lehet üres: '')
CSV_OSZLOP='4 3'                      # a CSV-hez: hányadik oszlop a felhasználónév, hányadik a csoport
CSV_TELJES='1 2'                      # a CSV-hez: hányadik oszlop(ok) adják a teljes nevet (ha van ilyen)
CSV_ELOTAG='g_'                       # a CSV-hez: ha a csoport neve elé kell valami (HR -> g_hr)
CSV_JEL=','                           # a CSV-hez: az elválasztó jel
CSV_TARTALOM='Vezeteknev,Keresztnev,Reszleg,Felhasznalonev
Kovacs,Janos,HR,kovacs.janos
Szabo,Eszter,IT,szabo.eszter
Toth,Gabor,Sales,toth.gabor
Horvath,Zsofia,IT,horvath.zsofia'     # ha a CSV-t is a szkriptnek kell létrehoznia (első sor a fejléc)
#TELJES_NEVEK='kiss.anna:Kiss Anna
#nagy.bela:Nagy Béla'                 # ha teljes név is kell - soronként felhasználó:teljes név
#KULON_JELSZO='kiss.anna:Anna2026!'   # ha valakinek más a jelszava - soronként felhasználó:jelszó
#PLUSZ_CSOPORT='g_logisztika: vezetes' # ha egy csoport minden tagja legyen tagja a másiknak is - ahová: KIK
#LEJARAT='90 mindenki'                # ha a jelszó ennyi nap után lejár - nap, utána KINEK
#JELSZO_FIX='g_diakok'                # ha a jelszavát NEM változtathatja meg, és az nem jár le - KINEK
#SUDO='kiss.anna'                     # ha rendszergazda is legyen (sudo) - KINEK
#NINCS_BELEPES='toth.cili'            # ha nem léphet be a gépre, csak megosztást / FTP-t használ - KINEK
#FIOK_VEGE='2026-12-31 toth.cili'     # ha a fiók egy napon megszűnik - dátum, utána KINEK
#LETILTVA='toth.cili'                 # ha a fiók legyen letiltva - KINEK
#ELSO_CSERE='mindenki'                # ha első belépéskor jelszót kell cserélni - KINEK
# ===== PARANCSOK - nem kell átírni =====
# [-] Segédek: kik = felhasználó, csoport vagy 'mindenki' -> nevek · nev = kisbetű, ékezet nélkül, szóköz helyett pont
kik() {
    local k; for k in $1; do
        if [ "$k" = mindenki ]; then awk -F: -v en="$SUDO_USER" '$3 > 1000 && $3 < 60000 && $1 != en {print $1}' /etc/passwd
        elif id "$k" >/dev/null 2>&1; then echo "$k"
        else getent group "$k" | cut -d: -f4 | tr ',' '\n'; fi
    done | grep . | sort -u
}
nev() { echo "$1" | LC_ALL=C.UTF-8 sed 's/^ *//; s/[ \r]*$//; s/ \+/./g; y/ÁÉÍÓÖŐÚÜŰáéíóöőúüű/AEIOOOUUUaeiooouuu/' | tr 'A-Z' 'a-z'; }
letrehoz() {  # letrehoz felhasználó csoport
    groupadd -f "$2"
    if ! id "$1" >/dev/null 2>&1; then
        useradd -m -s /bin/bash ${HOME_GYOKER:+-d "$HOME_GYOKER/$1"} "$1"
        echo "$1:$JELSZO" | chpasswd
        chmod 700 "$(getent passwd "$1" | cut -d: -f6)"
    fi
    usermod -aG "$2" "$1"
}
# [HOME_GYOKER] A home mappák gyökere
[ -n "$HOME_GYOKER" ] && mkdir -p "$HOME_GYOKER" && chmod 711 "$HOME_GYOKER"
# [CSOPORTOK JELSZO] Csoportok és tagjaik
while IFS=: read -r CS TAGOK; do
    [ -z "$CS" ] && continue
    CS=$(nev "$CS"); groupadd -f "$CS"
    for f in $TAGOK; do letrehoz "$(nev "$f")" "$CS"; done
done <<< "$CSOPORTOK"
# [SORSZAMOZOTT] Sorszámozott felhasználók
if [ -n "$SORSZAMOZOTT" ]; then
    IFS=: read -r CS ELOTAG TOLIG <<< "$SORSZAMOZOTT"
    for i in $(seq -w "${TOLIG%-*}" "${TOLIG#*-}"); do letrehoz "$ELOTAG$i" "$CS"; done
fi
# [CSV_FAJL CSV_OSZLOP CSV_TELJES CSV_ELOTAG CSV_JEL CSV_TARTALOM] Felhasználók CSV-ből (az első sor, a fejléc kimarad)
[ -n "$CSV_TARTALOM" ] && echo "$CSV_TARTALOM" > "${CSV_FAJL:=/root/dolgozok.csv}"
if [ -n "$CSV_FAJL" ]; then
    read -r N C <<< "${CSV_OSZLOP:-1 2}"
    while IFS='|' read -r f CS T; do
        [ -z "$f" ] && continue
        letrehoz "$(nev "$f")" "$CSV_ELOTAG$(nev "$CS")"
        [ -n "$T" ] && usermod -c "$T" "$(nev "$f")" 2>/dev/null
    done < <(tail -n +2 "$CSV_FAJL" | tr -d '\r"' | awk -F"${CSV_JEL:-;}" -v n="$N" -v c="$C" -v t="$CSV_TELJES" '{k = split(t, a, " "); s = ""; for (i = 1; i <= k; i++) s = s (i > 1 ? " " : "") $a[i]; print $n "|" $c "|" s}')
fi
# [TELJES_NEVEK] Teljes név
while IFS=: read -r f T; do [ -n "$f" ] && usermod -c "$T" "$f" 2>/dev/null; done <<< "$TELJES_NEVEK"
# [KULON_JELSZO] Eltérő jelszavak
[ -n "$KULON_JELSZO" ] && echo "$KULON_JELSZO" | chpasswd
# [PLUSZ_CSOPORT] Egy csoport minden tagja egy másik csoportba is
while IFS=: read -r CS K; do
    [ -n "$CS" ] && for f in $(kik "$K"); do usermod -aG "$CS" "$f"; done
done <<< "$PLUSZ_CSOPORT"
# [LEJARAT] A jelszó ennyi naponta lejár
for f in $(kik "${LEJARAT#* }"); do chage -M "${LEJARAT%% *}" "$f"; done
# [JELSZO_FIX] A jelszó nem módosítható és nem jár le
for f in $(kik "$JELSZO_FIX"); do chage -m 99999 -M -1 "$f"; done
# [SUDO] Rendszergazda jog
for f in $(kik "$SUDO"); do usermod -aG sudo "$f"; done
# [NINCS_BELEPES] Nem léphet be a gépre
for f in $(kik "$NINCS_BELEPES"); do usermod -s /usr/sbin/nologin "$f"; done
# [FIOK_VEGE] A fiók lejár egy napon
for f in $(kik "${FIOK_VEGE#* }"); do chage -E "${FIOK_VEGE%% *}" "$f"; done
# [LETILTVA] Letiltott fiók
for f in $(kik "$LETILTVA"); do usermod -L -e 1 "$f"; done
# [ELSO_CSERE] Első belépéskor kötelező jelszócsere
for f in $(kik "$ELSO_CSERE"); do chage -d 0 "$f"; done
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
awk -F: '$3 > 1000 && $3 < 60000 && $4 != "" {print "csoport: " $1 " · tagok: " $4}' /etc/group
for f in $(kik mindenki); do
    echo "$f · $(getent passwd "$f" | cut -d: -f5-7) · jelszó lejár: $(LC_ALL=C chage -l "$f" | sed -n 's/^Password expires.*: //p')"
done
