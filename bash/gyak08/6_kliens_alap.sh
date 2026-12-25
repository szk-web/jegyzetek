#!/bin/bash
# 6_kliens_alap.sh - SZERVEREN ÉS KLIENSEN IS: hálózat, gépnév, időzóna. Újra is futtatható.
# ===== VÁLTOZÓK =====
NEV='admin-pc'                        # a gép neve
IP='10.10.10.10/24'                   # fix cím/maszk (255.255.255.0 = /24) · ha DHCP-től kap címet: 'dhcp'
ATJARO='10.10.10.254'                 # átjáró (dhcp-nél nem számít)
DNS='10.10.10.1'                      # szerveren külső DNS · kliensen a szerver címe (dhcp-nél nem számít)
IDOZONA='Europe/Budapest'
TARTOMANY='iroda.local'               # ha van tartománynév a feladatban
MASIK_ZONA='intranet.local'           # ha a DNS-ben van második .local zóna is (kliensen: enélkül nem oldja fel a neveit)
#IPV6_KI='igen'                       # ha az IPv6-ot le kell tiltani
#BELSO_IP='172.16.10.1/24'            # ha KÉT kártya van (a szerver az útválasztó): a belső kártya címe
#SUDO_JELSZO_NELKUL='vizsga'          # ha ez a felhasználó jelszó nélkül használhassa a sudót
#NYELV='hu_HU.UTF-8'                  # ha a rendszer nyelve magyar legyen
#FRISSITES='igen'                     # ha teljes rendszerfrissítés is kell (sokáig tart)
# ===== PARANCSOK - nem kell átírni =====
# [-] Háttérfrissítés ki (különben fogja az apt-ot): ha éppen fut, megvárjuk
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
APT='apt-get -y -q -o DPkg::Lock::Timeout=600'
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
while pgrep unattended-upgr >/dev/null; do echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done
# [-] Kártyák: a külső az, amelyiken az internet van, a belső a másik
KULSO=$(ip route show default | awk '{print $5; exit}')
KARTYAK=$(ip -o link show | awk -F': ' '{sub(/@.*/,"",$2); print $2}' | grep '^e')
[ -z "$KULSO" ] && KULSO=$(echo "$KARTYAK" | head -1)
BELSO=$(echo "$KARTYAK" | grep -vx "$KULSO" | head -1)
[ -n "$BELSO_IP" ] && [ -z "$BELSO" ] && { echo 'HIBA: nincs második hálókártya'; exit 1; }
# [NEV IDOZONA] Gépnév, időzóna, apt csak IPv4-en, SSH jelszóval
mkdir -p /etc/cloud/cloud.cfg.d
echo 'preserve_hostname: true' > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
hostnamectl set-hostname "$NEV"
sed -i '/^127\.0\.1\.1/d' /etc/hosts
echo "127.0.1.1 $NEV${TARTOMANY:+.$TARTOMANY $NEV}" >> /etc/hosts
timedatectl set-timezone "$IDOZONA"
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf
# [IP ATJARO DNS] Hálózat tartósan (netplan); a telepítő régi hálózati fájljai félre
mkdir -p /root/netplan-mentes
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
grep -qs '^zone' /etc/bind/named.conf.local && DNS='127.0.0.1'      # ha itt már fut a DNS-szerver, a sajátját használja
N=/etc/netplan/01-vizsga.yaml
printf 'network:\n  version: 2\n  ethernets:\n    %s:\n' "$KULSO" > $N
chmod 600 $N
if [ "$IP" = dhcp ]; then
    printf '      dhcp4: true\n      dhcp4-overrides: {use-domains: true}\n' >> $N
else
    printf '      dhcp4: false\n      addresses: [%s]\n' "$IP" >> $N
    [ -n "$ATJARO" ] && printf '      routes: [{to: default, via: %s}]\n' "$ATJARO" >> $N
    printf '      nameservers:\n        addresses: [%s]\n' "${DNS// /, }" >> $N
    [ -n "$TARTOMANY" ] && echo "        search: [$TARTOMANY]" >> $N
fi
# [MASIK_ZONA] A második zóna is keresési tartomány legyen
if [ -n "$MASIK_ZONA" ]; then
    if [ "$IP" = dhcp ]; then printf '      nameservers:\n        search: [%s]\n' "$MASIK_ZONA" >> $N
    elif [ -n "$TARTOMANY" ]; then sed -i "s/search: \[$TARTOMANY/&, $MASIK_ZONA/" $N
    else echo "        search: [$MASIK_ZONA]" >> $N; fi
fi
# [IPV6_KI] IPv6 letiltása
[ -n "$IPV6_KI" ] && printf '      dhcp6: false\n      accept-ra: false\n      link-local: []\n' >> $N
[ -n "$IPV6_KI" ] && echo 'net.ipv6.conf.all.disable_ipv6 = 1' > /etc/sysctl.d/99-ipv6-ki.conf && sysctl -q --system
# [BELSO_IP] A második, belső kártya: fix cím, átjáró nélkül
[ -n "$BELSO_IP" ] && printf '    %s:\n      dhcp4: false\n      dhcp6: false\n      addresses: [%s]\n' "$BELSO" "$BELSO_IP" >> $N
# [-] A beállítások életbe léptetése
netplan apply
sleep 5
[ "$IP" = dhcp ] || resolvectl revert "$KULSO"      # a konzolon kézzel beírt DNS törlése
sshd -t && systemctl restart ssh
# [SUDO_JELSZO_NELKUL] sudo jelszó nélkül: előbb szintaxis-ellenőrzés (visudo -c), csak utána kerül a helyére
if [ -n "$SUDO_JELSZO_NELKUL" ]; then
    echo "$SUDO_JELSZO_NELKUL ALL=(ALL) NOPASSWD: ALL" > /root/sudo-proba
    visudo -cf /root/sudo-proba && install -m 440 /root/sudo-proba /etc/sudoers.d/90-vizsga
fi
# [NYELV] Magyar nyelv
if [ -n "$NYELV" ]; then
    $APT update
    $APT install language-pack-hu locales
    locale-gen "$NYELV"
    update-locale LANG="$NYELV"
    cat /etc/default/locale
fi
# [FRISSITES] Teljes frissítés: megváltozott beállítófájlnál sem kérdez, a régit tartja meg
if [ -n "$FRISSITES" ]; then
    $APT update
    $APT -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
hostname -f                           # a gép (teljes) neve
ip -4 -br addr | grep -v '^lo'        # a kártyák címei
ip route | grep default               # az átjáró
resolvectl dns                        # a DNS
timedatectl | grep 'Time zone'
ping -c 2 -W 2 8.8.8.8 | grep received     # 2 received
