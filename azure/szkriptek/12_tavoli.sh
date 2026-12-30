#!/bin/bash
# 12_tavoli.sh - AZURE: parancs vagy saját szkript futtatása a felhőben lévő gépeken, az eredmény fájlba. Újra is futtatható.
# ===== VÁLTOZÓK =====
CSOPORT='vizsga'                      # erőforráscsoport
GEPEK='web1'                          # melyik gépeken - nevek szóközzel
PARANCS='hostname; uptime; free -h; df -h /; ip -br a'   # mit futtasson rajtuk (rootként; Windowson PowerShell-parancs)
#SZKRIPT='23_rendszerinfo.sh'         # ha egy egész szkript fusson - fájl (a Bash-jegyzet bármelyik blokkja jó)
#WINDOWS='igen'                       # ha a gépek windowsosak
#TOMORIT='igen'                       # ha az eredmény tömörítve is kell (.tar.gz)
# ===== PARANCSOK - nem kell átírni =====
KI="eredmeny_$(date +%Y-%m-%d_%H%M)"; mkdir -p "$KI"
printf '%s\n' "$PARANCS" > "$KI/futtat.txt"
# [SZKRIPT] Egész szkript
[ -n "$SZKRIPT" ] && cp "$SZKRIPT" "$KI/futtat.txt"
MOD=RunShellScript
# [WINDOWS] Windowson PowerShell fut
[ -n "$WINDOWS" ] && MOD=RunPowerShellScript
# [GEPEK PARANCS] Gépenként: SSH és nyitott port nélkül, az Azure ügynökén át (gépenként kb. fél perc)
for g in $GEPEK; do
    echo "=== $g"
    az vm run-command invoke --resource-group "$CSOPORT" --name "$g" --command-id "$MOD" --scripts "@$KI/futtat.txt" --query 'value[].message' --output tsv | tee "$KI/$g.txt"
done
# [TOMORIT] Tömörítve
[ -n "$TOMORIT" ] && tar -czf "$KI.tar.gz" "$KI" && ls -lh "$KI.tar.gz"
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
ls -lh "$KI"
