#!/bin/bash
# 4_belepesi_ido.sh - SZERVER: DIAK2 csak munkanapokon 8-15 óra között léphet be (3.1 c)
# A logonHours megfelelője: pam_time - szabály a /etc/security/time.conf-ban, a modul bekapcsolva az sshd-nek és a konzolnak.
# Formátum: szolgáltatás;terminál;felhasználó;idő · Wk = munkanap (hétfő-péntek) · 0800-1500 = 8:00-15:00, a szerver helyi ideje

# ===== VÁLTOZÓK =====
FELH='diak2'
IDO='Wk0800-1500'
# ====================

mkdir -p /root/pam-mentes && cp --update=none /etc/pam.d/sshd /etc/pam.d/login /etc/security/time.conf /root/pam-mentes/

# Szabály (ha még nincs benne)
grep -q "^sshd;\*;$FELH;" /etc/security/time.conf || echo "sshd;*;$FELH;$IDO"  >> /etc/security/time.conf
grep -q "^login;\*;$FELH;" /etc/security/time.conf || echo "login;*;$FELH;$IDO" >> /etc/security/time.conf

# A pam_time modul a belépés "account" részébe, a közös szabályok (common-account) elé
for p in sshd login; do
    grep -q '^account.*pam_time.so' /etc/pam.d/$p || \
        sed -i '/^@include common-account/i account    required     pam_time.so' /etc/pam.d/$p
done

# Ellenőrzés
grep -v '^#' /etc/security/time.conf | grep .      # sshd;*;diak2;Wk0800-1500 · login;*;diak2;Wk0800-1500
grep -n '^account.*pam_time' /etc/pam.d/sshd /etc/pam.d/login
date '+most: %A %H:%M'                             # a szerver ideje - ehhez méri
