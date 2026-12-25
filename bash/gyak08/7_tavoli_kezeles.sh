#!/bin/bash
# 7_tavoli_kezeles.sh - KLIENS: parancsok futtatása a szerveren távolról, SSH-n (a WinRM / Invoke-Command megfelelője). Újra is futtatható.
# ===== VÁLTOZÓK =====
SZERVER='dc-core-01.iroda.local'      # a szerver neve vagy IP-címe
FELH='vizsga'                         # a szerveren ezzel a felhasználóval lép be
JELSZO='Password123'
# mit futtasson a szerveren - soronként egy parancs (amelyik nem kell, töröld ki a sorát)
PARANCSOK='hostname; ip -4 -br addr
echo "-- szabad hely:"; df -h / | tail -1
echo "-- a rendszernapló utolsó 10 sora:"; sudo journalctl -n 10 --no-pager -o short-iso
echo "-- állapot:"; szerver-allapot'
#PORT='2222'                          # ha a szerver SSH-ja nem a 22-es porton van
KULCCSAL='igen'                       # ha jelszó nélkül, kulccsal kell belépni (a kulcs elkészül és átkerül a szerverre)
KIMENET='szerver_jelentes.txt'        # ha az eredményt fájlba is kell menteni - fájlnév (a saját home mappádba kerül)
# ===== PARANCSOK - nem kell átírni =====
# [-] Telepítés; az ssh ne kérdezzen rá a szerver kulcsára
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
APT='apt-get -y -q -o DPkg::Lock::Timeout=600'
$APT update
$APT install sshpass openssh-client
U=$(getent passwd "$SUDO_USER" | cut -d: -f6)
SSHO="-o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 -o NumberOfPasswordPrompts=1"
en() { runuser -u "$SUDO_USER" -- "$@"; }      # a saját felhasználód nevében, nem rootként
BELEP="sshpass -p $JELSZO ssh"
# [KULCCSAL] Kulcs készítése (-N '': nem kér jelszót) és átmásolása a szerverre
if [ -n "$KULCCSAL" ]; then
    [ -f "$U/.ssh/id_ed25519" ] || en ssh-keygen -q -t ed25519 -N '' -f "$U/.ssh/id_ed25519"
    en sshpass -p "$JELSZO" ssh-copy-id $SSHO -p "${PORT:-22}" "$FELH@$SZERVER" 2>&1 | grep -E 'Number of|already exist'
    BELEP='ssh -o BatchMode=yes'               # innentől jelszó nélkül
fi
# [SZERVER FELH JELSZO PARANCSOK] A parancsok a szerveren futnak; a sudo-nak a jelszót a bemeneten adjuk át
{
    echo "== $SZERVER ($FELH) - $(date '+%F %T') =="
    printf 'sudo() { echo "%s" | command sudo -S -p "" "$@"; }\n%s\n' "$JELSZO" "$PARANCSOK" | en $BELEP $SSHO -p "${PORT:-22}" "$FELH@$SZERVER" bash -s
} 2>&1 | tee /root/tavoli.txt
# [KIMENET] Mentés fájlba
if [ -n "$KIMENET" ]; then install -o "$SUDO_USER" -m 644 /root/tavoli.txt "$U/$KIMENET"; ls -l "$U/$KIMENET"; fi
