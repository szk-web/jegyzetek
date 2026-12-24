#!/bin/bash
# 6_ellenorzes.sh - SZERVER: kvóta állása, fájlok, eldobott idegen ping, mentések

echo '== Mappakvóta =='
repquota -P -v -s /srv/VallalatiAdatok 2>&1 | grep -E 'hard|penzugy'
ls -l /srv/VallalatiAdatok/Penzugy                 # proba.txt (kiss.anna, g_penzugy) · mp3 nincs
echo '== Eldobott ping az idegen címről =='
journalctl -k --no-pager | grep 'UFW BLOCK' | grep -oE 'SRC=10[^ ]*|PROTO=ICMP' | sort -u   # PROTO=ICMP, SRC=10.99.99.10
echo '== Mentések =='
ls -lh /mnt/E/*.tar.gz
echo '== Szolgáltatások, tűzfal =='
systemctl is-active named smbd ssh
ufw status | head -1
