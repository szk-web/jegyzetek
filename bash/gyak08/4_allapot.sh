#!/bin/bash
# 4_allapot.sh - SZERVER: állapotfigyelő függvény saját parancsként (processzor, memória, lemez, szolgáltatások). Újra is futtatható.
# ===== VÁLTOZÓK =====
PARANCS_NEV='szerver-allapot'         # ezzel a névvel lehet majd bárhonnan futtatni
SZOLGALTATASOK='ssh named ufw'        # ezek állapotát mutatja (ssh named smbd apache2 isc-dhcp-server proftpd chrony cron)
#LEMEZ_KUSZOB='80'                    # ha figyelmeztetni kell a teli lemezre - hány százalék fölött
#NAPLO_SOROK='10'                     # ha a rendszernapló utolsó sorai is kellenek - hány sor
# ===== PARANCSOK - nem kell átírni =====
# [PARANCS_NEV SZOLGALTATASOK] A függvény egy saját szkriptfájlba kerül ('VEGE2' aposztrófban: a $ jelek szó szerint maradnak)
F="/usr/local/bin/$PARANCS_NEV"
printf '#!/bin/bash\nSZOLGALTATASOK="%s"; LEMEZ_KUSZOB="%s"; NAPLO_SOROK="%s"\n' "$SZOLGALTATASOK" "$LEMEZ_KUSZOB" "$NAPLO_SOROK" > "$F"
cat >> "$F" <<'VEGE2'
szerver_allapot() {
    echo "== $(hostname) - $(date '+%F %T') =="
    echo "CPU terhelés: $(LC_ALL=C top -bn2 -d1 | awk '/^%Cpu/ {t = 100 - $8} END {printf "%.0f", t}') %"
    echo "Szabad memória: $(free -m | awk '/^Mem/ {print $7}') MB"
    echo "Szabad hely (/): $(df -h --output=avail / | tail -1 | xargs)"
    for s in $SZOLGALTATASOK; do printf '%-18s %s\n' "$s" "$(systemctl is-active "$s")"; done
    # [LEMEZ_KUSZOB]
    if [ -n "$LEMEZ_KUSZOB" ]; then
        df -x tmpfs -x devtmpfs --output=pcent,target | tail -n +2 | tr -d ' %' | while IFS=/ read -r p m; do
            [ "$p" -gt "$LEMEZ_KUSZOB" ] && echo "FIGYELEM: /$m $p% foglalt"
        done
    fi
    # [NAPLO_SOROK]
    [ -n "$NAPLO_SOROK" ] && journalctl -n "$NAPLO_SOROK" --no-pager -o short-iso
    return 0
}
szerver_allapot
VEGE2
chmod 755 "$F"
# [-] Ellenőrzés: futtatás a saját nevén
echo '== ELLENŐRZÉS =='
"$PARANCS_NEV"
