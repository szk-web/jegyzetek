#!/bin/bash
# 1_szerver_alap.sh - SZERVER (dc-ceg-01): statikus IP, IPv6 ki, gépnév, időzóna, SSH, tűzfal,
# vállalati mappák külön LVM-köteten (a mappakvóta miatt: ext4 projektkvótával)
# Újra is futtatható: a meglévő kötetet nem formázza (utána a 2. szkript is kell, mert a DNS visszaáll 8.8.8.8-ra).

# ===== VÁLTOZÓK =====
NEV='dc-ceg-01'
TARTOMANY='cegem.local'
IP='192.168.50.1'
PREFIX=24
GW='192.168.50.254'
DNS='8.8.8.8'                        # a 2. szkript átállítja a saját DNS-re (127.0.0.1)
GYOKER='/srv/VallalatiAdatok'
MAPPAK='Penzugy Logisztika Kozos'
KOTET_GB=5                           # az adatkötet mérete
# ====================

KARTYA=$(ip route show default | awk '{print $5; exit}')
echo "Hálókártya: $KARTYA"
[ -z "$KARTYA" ] && { echo 'HIBA: nincs alapértelmezett útvonal - előbb a kézi konzolsorok (1.1)'; exit 1; }

# Háttérfrissítés ki. Ha éppen fut, szabályosan leáll (a megkezdett csomagot befejezi) - megvárjuk, különben fogja az apt-ot
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
for i in $(seq 120); do pgrep unattended-upgr >/dev/null || break; echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done
pgrep -a unattended-upgr || echo 'Háttérfrissítés: NEM FUT'

# Statikus IP tartósan; link-local: [] = IPv6-cím sem kell a kártyára
mkdir -p /root/netplan-mentes /etc/cloud/cloud.cfg.d
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
echo 'preserve_hostname: true'     > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: false
      dhcp6: false
      accept-ra: false
      link-local: []
      addresses: [$IP/$PREFIX]
      routes:
        - to: default
          via: $GW
      nameservers:
        addresses: [$DNS]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml

# IPv6 letiltása a kártyán (a Disable-NetAdapterBinding ms_tcpip6 megfelelője)
echo "net.ipv6.conf.$KARTYA.disable_ipv6 = 1" > /etc/sysctl.d/99-ipv6-ki.conf
sysctl -q -p /etc/sysctl.d/99-ipv6-ki.conf
netplan apply
sleep 3
resolvectl revert "$KARTYA"          # a konzolon kézzel beírt DNS erősebb lenne a netplannál

hostnamectl set-hostname "$NEV"
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV.$TARTOMANY $NEV/" /etc/hosts
timedatectl set-timezone Europe/Budapest
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4

# SSH + tűzfal; előbb az engedélyezés, utána a bekapcsolás
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install openssh-server ufw lvm2 quota acl
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf
sshd -t && systemctl restart ssh
ufw allow 22/tcp
ufw --force enable

# Adatkötet: a telepítő a lemez felét szabadon hagyta az LVM-csoportban (ubuntu-vg), abból kap 5 GB-ot
VG=$(vgs --noheadings -o vg_name | awk '{print $1; exit}')
vgs                                  # VFree: a szabad hely
lvs --noheadings -o lv_name | grep -qw adatok || lvcreate -y -W y -L ${KOTET_GB}G -n adatok "$VG"
LV="/dev/$VG/adatok"
[ -e "$LV" ] || { echo "HIBA: nincs $KOTET_GB GB szabad hely az LVM-csoportban (vgs: VFree)"; exit 1; }
modprobe quota_v2 2>/dev/null
# -O project,quota: mappánkénti (projekt) kvóta - ez az FSRM megfelelője
blkid "$LV" >/dev/null || mkfs.ext4 -q -L VallalatiAdatok -O project,quota -E quotatype=prjquota "$LV"
mkdir -p "$GYOKER"
grep -q " $GYOKER " /etc/fstab || echo "LABEL=VallalatiAdatok $GYOKER ext4 defaults,nofail,prjquota 0 2" >> /etc/fstab
systemctl daemon-reload
mount -a
for m in $MAPPAK; do mkdir -p "$GYOKER/$m"; done

# Ellenőrzés
ip -br addr show "$KARTYA"           # csak 192.168.50.1/24, IPv6-cím (fe80...) nincs
ip route | grep default              # default via 192.168.50.254
hostname -f                          # dc-ceg-01.cegem.local
timedatectl | grep 'Time zone'       # Europe/Budapest
df -h "$GYOKER"                      # kb. 5G
ls "$GYOKER"                         # Kozos Logisztika Penzugy (+ lost+found)
ufw status | grep -E 'Status|ALLOW'  # active · 22/tcp ALLOW
ping -c 2 -W 2 8.8.8.8               # 2 received
