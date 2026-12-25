#!/bin/bash
# 7_tavoli_kezeles.sh - KLIENS: SSH-kulcs, majd lekérdezés a szerverről jelszó nélkül (az Invoke-Command megfelelője)

# ===== VÁLTOZÓK =====
SZERVER='dc-core-01.iroda.local'
FELH='vizsga'
JELSZO='Password123'
KIMENET="/home/$SUDO_USER/szerver_jelentes.txt"
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install sshpass

# Kulcs a saját felhasználónak (-N '': nem kér jelszót), átmásolás a szerverre
en() { runuser -u "$SUDO_USER" -- "$@"; }          # a saját felhasználód nevében, nem rootként
[ -f "/home/$SUDO_USER/.ssh/id_ed25519" ] || en ssh-keygen -q -t ed25519 -N '' -f "/home/$SUDO_USER/.ssh/id_ed25519"
en sshpass -p "$JELSZO" ssh-copy-id -o StrictHostKeyChecking=accept-new "$FELH@$SZERVER" 2>&1 | grep -E 'Number of|already exist'

# Parancsok a szerveren - innentől jelszó nélkül (BatchMode: ha mégis kérdezne, hibát ad, nem vár)
en ssh -o BatchMode=yes "$FELH@$SZERVER" bash -s <<VEGE2 | tee "$KIMENET"
hostname
echo '-- szabad hely:'; df -h / | tail -1
echo '-- a rendszernapló utolsó 10 sora:'; echo '$JELSZO' | sudo -S -p '' journalctl -n 10 --no-pager -o short-iso
echo '-- állapot:'; szerver-allapot
VEGE2

echo '== ELLENŐRZÉS =='
ls -l "$KIMENET"
