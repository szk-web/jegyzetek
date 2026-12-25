#!/bin/bash
# 3_biztonsag.sh - SZERVER: jelszó- és zárolási házirend, sec_admin csak a belső hálóról léphet be. Újra is futtatható.
# Vissza a gyári állapotra: sudo sh -c "cp /root/pam-mentes/* /etc/pam.d/"

# ===== VÁLTOZÓK =====
MINHOSSZ=10
FAJTA=3                               # kisbetű / nagybetű / szám / írásjel közül legalább ennyi (bonyolultság)
ELOZMENY=5                            # az utolsó ennyi jelszó nem használható újra
HIBA=3                                # ennyi rossz jelszó után zárol
ZAROLAS_MP=900                        # 15 perc másodpercben
CSOPORT='rendszergazdak'              # az OU helyett
FELH='sec_admin'
JELSZO='SecAdmin2026!@'
HONNAN='172.20.0.0/24'                # FELH csak innen léphet be (egyetlen gép esetén: a gép címe)
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install libpam-pwquality
mkdir -p /root/pam-mentes
cp --update=none /etc/pam.d/common-* /etc/pam.d/sshd /root/pam-mentes/

# Csoport és felhasználó
groupadd -f "$CSOPORT"
if ! id "$FELH" >/dev/null 2>&1; then
    useradd -m -s /bin/bash -G "$CSOPORT" "$FELH"
    echo "$FELH:$JELSZO" | chpasswd
fi

# Jelszóházirend: hossz + bonyolultság (pwquality), előzmény (pwhistory)
cat > /etc/pam.d/common-password <<VEGE2
password requisite pam_pwquality.so retry=1 minlen=$MINHOSSZ minclass=$FAJTA dictcheck=0
password requisite pam_pwhistory.so remember=$ELOZMENY use_authtok
password [success=1 default=ignore] pam_unix.so use_authtok yescrypt
password requisite pam_deny.so
password required pam_permit.so
VEGE2

# Zárolás: előtte ellenőriz (preauth), rossz jelszónál számol (authfail), sikeres belépés nulláz (common-account)
printf 'deny = %s\nunlock_time = %s\nfail_interval = %s\n' $HIBA $ZAROLAS_MP $ZAROLAS_MP > /etc/security/faillock.conf
cat > /etc/pam.d/common-auth <<'VEGE2'
auth requisite pam_faillock.so preauth
auth [success=2 default=ignore] pam_unix.so nullok try_first_pass
auth [default=die] pam_faillock.so authfail
auth requisite pam_deny.so
auth required pam_permit.so
auth optional pam_cap.so
VEGE2
grep -q pam_faillock /etc/pam.d/common-account || echo 'account required pam_faillock.so' >> /etc/pam.d/common-account

# Honnan léphet be SSH-n (a LogonWorkstations megfelelője): pam_access. A + sor enged, a - sor tilt, az első találat számít
sed -i "/:$FELH:/d" /etc/security/access.conf
printf '+:%s:%s\n-:%s:ALL\n' $FELH $HONNAN $FELH >> /etc/security/access.conf
grep -q '^account.*pam_access' /etc/pam.d/sshd || sed -i '/^@include common-account/i account required pam_access.so' /etc/pam.d/sshd

echo '== ELLENŐRZÉS =='
id "$FELH"
grep -E 'pwquality|pwhistory' /etc/pam.d/common-password
cat /etc/security/faillock.conf
grep -v '^#' /etc/security/access.conf | grep .
