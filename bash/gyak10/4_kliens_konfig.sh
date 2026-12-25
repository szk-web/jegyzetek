#!/bin/bash
# 4_kliens_konfig.sh - KLIENS (kliens-dev-01): IP, gépnév, proxy, tűzfal, folyamatlista a szerver megosztására. Újra is futtatható.

# ===== VÁLTOZÓK =====
NEV='kliens-dev-01'
TARTOMANY='prod.local'
IP='192.168.100.20/24'
ATJARO='192.168.100.254'
DNS='192.168.100.1'                   # a szerver
PROXY='http://192.168.100.250:8080'
KIVETEL='localhost,127.0.0.1,.prod.local'        # ezekhez nem kell proxy
BELSO='192.168.100.0/24'              # SSH csak innen, minden más bejövő tiltva
SZERVER='dc-prod-01.prod.local'
MEGOSZTAS='Projektek'
FELH='fejleszto1'
JELSZO='Prod2026!'
IDOZONA='Europe/Budapest'
# ====================

# Háttérfrissítés ki (különben fogja az apt-ot): ha éppen fut, megvárjuk
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
while pgrep unattended-upgr >/dev/null; do echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done

# Gépnév, időzóna, apt csak IPv4-en, SSH jelszóval is
mkdir -p /etc/cloud/cloud.cfg.d /root/netplan-mentes
echo 'preserve_hostname: true' > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
hostnamectl set-hostname "$NEV"
sed -i '/^127\.0\.1\.1/d' /etc/hosts
echo "127.0.1.1 $NEV.$TARTOMANY $NEV" >> /etc/hosts
timedatectl set-timezone "$IDOZONA"
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf

# Statikus IP tartósan (netplan)
KARTYA=$(ip route show default | awk '{print $5; exit}')
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: false
      addresses: [$IP]
      routes: [{to: default, via: $ATJARO}]
      nameservers:
        addresses: [$DNS]
        search: [$TARTOMANY]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 5
resolvectl revert "$KARTYA"           # a konzolon kézzel beírt DNS törlése
sshd -t && systemctl restart ssh

# Telepítés MÉG a proxy beállítása előtt (ez a proxy a laborban nem létezik; ismételt futásnál itt kikapcsoljuk)
rm -f /etc/apt/apt.conf.d/95-proxy
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=600 update
apt-get -y -q -o DPkg::Lock::Timeout=600 install smbclient ufw curl

# Futó folyamatok listája a szerver megosztására
ps -eo user,pid,%cpu,%mem,comm --sort=-%mem > /tmp/kliens_folyamatok.txt
smbclient "//$SZERVER/$MEGOSZTAS" -U "$FELH%$JELSZO" -c 'lcd /tmp; put kliens_folyamatok.txt; ls kliens*'

# Proxy minden felhasználónak és programnak (/etc/environment), külön az apt-nak
sed -i '/_proxy=/Id' /etc/environment
printf 'http_proxy="%s"\nhttps_proxy="%s"\nno_proxy="%s"\n' "$PROXY" "$PROXY" "$KIVETEL" >> /etc/environment
echo "Acquire::http::Proxy \"$PROXY\";" > /etc/apt/apt.conf.d/95-proxy

# Tűzfal: minden bejövő tiltva, SSH csak a belső hálóról
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing
ufw allow from "$BELSO" to any port 22 proto tcp
ufw --force enable

echo '== ELLENŐRZÉS =='
hostname -f                           # a gép teljes neve
ip -4 -br addr show "$KARTYA"
resolvectl dns "$KARTYA"
ping -c 2 -W 2 8.8.8.8 | grep received     # 2 received (a ping nem megy a proxyn át)
echo '-- proxy (új belépésnél):'; su - "$SUDO_USER" -c 'env | grep -i _proxy'
grep Proxy /etc/apt/apt.conf.d/95-proxy
echo '-- tűzfal:'; ufw status verbose | grep -E 'Status|Default|22'
