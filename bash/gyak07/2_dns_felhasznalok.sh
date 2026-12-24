#!/bin/bash
# 2_dns_felhasznalok.sh - SZERVER: DNS (cegem.local + reverz zóna, PTR), g_penzugy csoport, felhasználók,
# a "Vezérlőpult tiltása" házirend megfelelője: a csoport nem futtathatja a rendszerbeállító parancsokat

# ===== VÁLTOZÓK =====
TARTOMANY='cegem.local'
SZERVER='dc-ceg-01'
SZERVER_IP='192.168.50.1'
KLIENS='kliens-pu01'
KLIENS_IP='192.168.50.10'
REVZONA='50.168.192.in-addr.arpa'    # a hálózat első 3 száma fordítva
CSOPORT='g_penzugy'
FELHASZNALOK='kiss.anna nagy.bela'
JELSZO='Ceg2026!'
TILTOTT='systemctl hostnamectl timedatectl localectl netplan'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install bind9 bind9-utils bind9-dnsutils acl
KARTYA=$(ip route show default | awk '{print $5; exit}')

cat > /etc/bind/named.conf.options <<VEGE2
options {
    directory "/var/cache/bind";
    forwarders { 8.8.8.8; };
    forward only;
    allow-query { any; };
    recursion yes;
    dnssec-validation no;
    listen-on { 127.0.0.1; $SZERVER_IP; };
    listen-on-v6 { none; };
};
VEGE2
for z in $TARTOMANY $REVZONA; do
    grep -q "\"$z\"" /etc/bind/named.conf.local || cat >> /etc/bind/named.conf.local <<VEGE2
zone "$z" {
    type master;
    file "/etc/bind/db.$z";
};
VEGE2
done
FEJ="\$TTL 86400
@ IN SOA $SZERVER.$TARTOMANY. root.$TARTOMANY. ( $(date +%Y%m%d)01 3600 900 604800 86400 )
@ IN NS  $SZERVER.$TARTOMANY."
# Címkeresési zóna: név -> IP
cat > /etc/bind/db.$TARTOMANY <<VEGE2
$FEJ
@        IN A   $SZERVER_IP
$SZERVER IN A   $SZERVER_IP
$KLIENS  IN A   $KLIENS_IP
VEGE2
# Reverz zóna: IP utolsó száma -> név (PTR), a név végén pont
cat > /etc/bind/db.$REVZONA <<VEGE2
$FEJ
${SZERVER_IP##*.}  IN PTR $SZERVER.$TARTOMANY.
${KLIENS_IP##*.} IN PTR $KLIENS.$TARTOMANY.
VEGE2
named-checkconf && for z in $TARTOMANY $REVZONA; do named-checkzone $z /etc/bind/db.$z; done
systemctl restart named
ufw allow 53

# A szerver is a saját DNS-ét használja, keresési tartomány: cegem.local
sed -i 's/addresses: \[8\.8\.8\.8\]/addresses: [127.0.0.1]/' /etc/netplan/01-vizsga.yaml
grep -q 'search:' /etc/netplan/01-vizsga.yaml || sed -i "s/^\( *\)addresses: \[127\.0\.0\.1\]/&\n\1search: [$TARTOMANY]/" /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3
resolvectl revert "$KARTYA"

# Csoport (az OU és a G_Penzugy helyett) és felhasználók
groupadd -f $CSOPORT
for f in $FELHASZNALOK; do
    id "$f" >/dev/null 2>&1 || useradd -m -s /bin/bash -G $CSOPORT "$f"
    echo "$f:$JELSZO" | chpasswd
done

# Házirend: a csoport nem futtathatja a rendszerbeállító parancsokat (ACL: nincs joga a programfájlhoz)
for p in $TILTOTT; do setfacl -m g:$CSOPORT:--- "$(readlink -f "$(command -v $p)")"; done

# Ellenőrzés
systemctl is-active named                          # active
dig +short @$SZERVER_IP $SZERVER.$TARTOMANY        # 192.168.50.1
dig +short @$SZERVER_IP -x $SZERVER_IP             # dc-ceg-01.cegem.local. (PTR)
dig +short @$SZERVER_IP bme.hu                     # IP-cím: a továbbítón keresztül
resolvectl dns $KARTYA                             # 127.0.0.1
getent group $CSOPORT                              # kiss.anna,nagy.bela
runuser -u kiss.anna -- hostnamectl 2>&1 | tail -1 # Permission denied (helyes)
runuser -u vizsga -- hostnamectl --static          # más felhasználónál működik
