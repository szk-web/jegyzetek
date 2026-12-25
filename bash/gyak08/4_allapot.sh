#!/bin/bash
# 4_allapot.sh - SZERVER: állapotfigyelő függvény, szerver-allapot néven bárhonnan futtatható

# 'VEGE2' aposztrófban: a $ jelek szó szerint kerülnek a fájlba
cat > /usr/local/bin/szerver-allapot <<'VEGE2'
#!/bin/bash
SZOLGALTATASOK='ssh named ufw'
szerver_allapot() {
    echo "== $(hostname) - $(date '+%F %T') =="
    echo "CPU terhelés: $(vmstat 1 2 | tail -1 | awk '{print 100 - $15}') %"      # 100 - üresjárat (vmstat 15. oszlopa)
    echo "Szabad memória: $(free -m | awk '/^Mem/ {print $7}') MB"
    for s in $SZOLGALTATASOK; do printf '%-10s %s\n' "$s" "$(systemctl is-active $s)"; done
}
szerver_allapot
VEGE2
chmod 755 /usr/local/bin/szerver-allapot

echo '== ELLENŐRZÉS =='
szerver-allapot
