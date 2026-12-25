#!/bin/bash
# 2_csv_import.sh - SZERVER: dolgozók felvétele CSV-ből, részlegenként csoporttal. Újra is futtatható.

# ===== VÁLTOZÓK =====
CSV='/root/dolgozok.csv'
JELSZO='Iroda2026!'
ELOTAG='g_'                           # a csoport neve: g_ + részleg kisbetűvel (HR -> g_hr)
# ====================

# 1) A CSV elkészítése
cat > "$CSV" <<'VEGE2'
Vezeteknev,Keresztnev,Reszleg,Felhasznalonev
Kovacs,Janos,HR,kovacs.janos
Szabo,Eszter,IT,szabo.eszter
Toth,Gabor,Sales,toth.gabor
Horvath,Zsofia,IT,horvath.zsofia
VEGE2

# 2) Soronként beolvasás (a fejléc kimarad): csoport, felhasználó, teljes név, jelszó, tagság
while IFS=, read -r VEZETEK KERESZT RESZLEG LOGIN; do
    CS="$ELOTAG${RESZLEG,,}"          # ,, = kisbetűsre
    groupadd -f "$CS"
    id "$LOGIN" >/dev/null 2>&1 || useradd -m -s /bin/bash "$LOGIN"
    usermod -c "$VEZETEK $KERESZT" -aG "$CS" "$LOGIN"
    echo "$LOGIN:$JELSZO" | chpasswd
done < <(tail -n +2 "$CSV")

echo '== ELLENŐRZÉS =='
getent group | grep "^$ELOTAG"        # g_hr, g_it, g_sales a tagokkal
while IFS=, read -r _ _ _ LOGIN; do getent passwd "$LOGIN"; done < <(tail -n +2 "$CSV")      # teljes név, home mappa
