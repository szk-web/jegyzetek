#!/bin/bash
# 3_riport_es_utemezes.sh - SZERVER: napi riport szkript + ütemezett feladat (minden nap 07:00, root). Újra is futtatható.

# ===== VÁLTOZÓK =====
RIPORT='/usr/local/sbin/napi_riport.sh'
FELADAT='napi_riport'                 # a /etc/cron.d fájl neve (pont nélkül!)
IDO='0 7 * * *'                       # perc óra nap hónap hétnap: minden nap 07:00
KIMENET='/srv/Projektek'              # ide kerül a két riport
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 install cron

# A riport szkript megírása ('VEGE2' aposztrófban: a $ jelek szó szerint kerülnek a fájlba)
cat > "$RIPORT" <<'VEGE2'
#!/bin/bash
# napi_riport.sh - aktív felhasználók CSV-be + leállt automatikus szolgáltatások
KIMENET='IDE'
PATH=/usr/sbin:/usr/bin:/sbin:/bin

# Aktív = van jelszava és nincs letiltva (passwd -S: P)
echo 'nev,csoportok,home' > "$KIMENET/aktiv_felhasznalok.csv"
awk -F: '$3 >= 1000 && $3 < 60000 {print $1, $6}' /etc/passwd | while read -r f h; do
    [ "$(passwd -S "$f" | cut -d' ' -f2)" = P ] && echo "$f,$(id -nG "$f"),$h" >> "$KIMENET/aktiv_felhasznalok.csv"
done

# Automatikusan induló (enabled), de most nem futó szolgáltatások
{
    echo "== $(hostname) - $(date '+%F %T') =="
    for s in $(systemctl list-unit-files --type=service --state=enabled --no-legend | awk '{print $1}' | grep -v '@'); do
        a=$(systemctl is-active "$s"); [ "$a" = active ] || printf '%-45s %s\n' "$s" "$a"
    done
} > "$KIMENET/leallt_szolgaltatasok.txt"
VEGE2
sed -i "s|^KIMENET='IDE'|KIMENET='$KIMENET'|" "$RIPORT"
chmod 750 "$RIPORT"
bash -n "$RIPORT" && echo 'A riport szkript: rendben'

# Ütemezett feladat: root nevében (a SYSTEM megfelelője)
echo "$IDO root $RIPORT" > "/etc/cron.d/$FELADAT"
systemctl enable -q --now cron

# Próba: ugyanezt a cron futtassa le a következő percben, ne kézzel indítsuk
rm -f "$KIMENET/aktiv_felhasznalok.csv" "$KIMENET/leallt_szolgaltatasok.txt"
echo "* * * * * root $RIPORT" > /etc/cron.d/proba
echo 'Várok a cron első futására (legfeljebb másfél perc)...'
for i in $(seq 45); do [ -s "$KIMENET/leallt_szolgaltatasok.txt" ] && break; sleep 2; done
rm -f /etc/cron.d/proba
while pgrep -f "$RIPORT" >/dev/null; do sleep 1; done     # amíg a riport végez

echo '== ELLENŐRZÉS =='
cat "/etc/cron.d/$FELADAT"
ls -l "$KIMENET"/aktiv_felhasznalok.csv "$KIMENET"/leallt_szolgaltatasok.txt
cat "$KIMENET/aktiv_felhasznalok.csv"
head -8 "$KIMENET/leallt_szolgaltatasok.txt"
