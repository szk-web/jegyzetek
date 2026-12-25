#!/bin/bash
# 5_tuzfal.sh - SZERVER: távoli kezelés (SSH) és DNS csak a belső hálóról, minden más bejövő tiltva. Újra is futtatható.

# ===== VÁLTOZÓK =====
HALO='10.10.10.0/24'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 install ufw
ufw --force reset >/dev/null          # tiszta lap; --force: nem kérdez
ufw default deny incoming
ufw allow from $HALO to any port 22 proto tcp      # előbb az engedély, utána a bekapcsolás
ufw allow from $HALO to any port 53
ufw --force enable

echo '== ELLENŐRZÉS =='
ufw status verbose
