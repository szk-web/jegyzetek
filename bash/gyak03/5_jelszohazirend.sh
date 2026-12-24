#!/bin/bash
# 5_jelszohazirend.sh - SZERVER: jelszó min. 3 karakter, komplexitás ki, 3 rossz jelszó után 30 perc zárolás (3.1 d)
# Jelszóhossz: pam_unix (common-password) · zárolás: pam_faillock (common-auth, common-account, faillock.conf)
# A PAM-fájlok mentése: /root/pam-mentes - ha valami elromlik, onnan vissza lehet másolni.

# ===== VÁLTOZÓK =====
MINHOSSZ=3
HIBA=3                               # ennyi rossz jelszó után zárol
ZAROLAS_MP=1800                      # 30 perc másodpercben
# ====================

mkdir -p /root/pam-mentes && cp --update=none /etc/pam.d/common-* /etc/security/faillock.conf /root/pam-mentes/

# Jelszó: az "obscure" (komplexitás-ellenőrzés) helyett minlen=3
sed -i "s/pam_unix.so obscure/pam_unix.so minlen=$MINHOSSZ/" /etc/pam.d/common-password

# Zárolás beállításai
sed -i '/^deny\|^unlock_time\|^fail_interval/d' /etc/security/faillock.conf
printf 'deny = %s\nunlock_time = %s\nfail_interval = %s\n' $HIBA $ZAROLAS_MP $ZAROLAS_MP >> /etc/security/faillock.conf

# pam_faillock a hitelesítésbe: előtte ellenőriz (preauth), rossz jelszónál számol (authfail), jónál nulláz (authsucc)
if ! grep -q pam_faillock /etc/pam.d/common-auth; then
    sed -i '/^auth.*pam_unix.so/i auth\trequisite\t\t\tpam_faillock.so preauth' /etc/pam.d/common-auth
    sed -i '/^auth.*pam_unix.so/a auth\t[default=die]\t\t\tpam_faillock.so authfail\nauth\tsufficient\t\t\tpam_faillock.so authsucc' /etc/pam.d/common-auth
fi
grep -q pam_faillock /etc/pam.d/common-account || echo -e 'account\trequired\t\t\tpam_faillock.so' >> /etc/pam.d/common-account

# Ellenőrzés
grep '^password.*pam_unix' /etc/pam.d/common-password   # ... pam_unix.so minlen=3 yescrypt
grep -v '^#' /etc/security/faillock.conf | grep . # deny = 3 · unlock_time = 1800 · fail_interval = 1800
grep -v '^#' /etc/pam.d/common-auth | grep .      # preauth · pam_unix · authfail · authsucc
grep faillock /etc/pam.d/common-account
