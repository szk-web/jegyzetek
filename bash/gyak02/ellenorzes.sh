#!/bin/bash
# ellenorzes.sh - a felhasználók nevében próbál írni (touch), ha nem megy, olvasni (ls)
for u in tanar1 diak1 konyvtaros; do
    echo "== $u =="
    for m in /megosztasok/*/; do
        n=$(basename "$m")
        sudo -u "$u" touch "$m/proba.txt" 2>/dev/null && { rm -f "$m/proba.txt"; echo "$n: IR"; continue; }
        sudo -u "$u" ls "$m" >/dev/null 2>&1 && echo "$n: csak olvas" || echo "$n: NINCS hozzaferes"
    done
done
