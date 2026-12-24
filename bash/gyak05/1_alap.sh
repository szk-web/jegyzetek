#!/bin/bash
# 1_alap.sh - SZERVER (vizsga2): két kártya tartósan, gépnév, időzóna, SSH, 20 GB-os Home lemez -> /mnt/E (E: meghajtó)
# Külső kártya (eth0): Vizsga switch, internet a gazdagép NAT-ján · belső kártya (eth1): Belso switch, 10.200.20.1
# CSAK EGYSZER futtasd: a 20 GB-os lemezt formázza, és az fstab végére ír.

# ===== VÁLTOZÓK =====
NEV='vizsga2'
TARTOMANY='vizsga.local'
KULSO_IP='192.168.10.1'
KULSO_GW='192.168.10.254'
DNS='8.8.8.8'                        # a 2. szkript átállítja a saját DNS-re
BELSO_IP='10.200.20.1'
MERET_GB=20                          # erről a méretről ismerjük fel az új lemezt
CSATOL='/mnt/E'
CIMKE='Home'
# ====================

# A külső kártya az, amelyiken az alapértelmezett útvonal megy (a kézi sorokból), a belső a másik
KULSO=$(ip route show default | awk '{print $5; exit}')
BELSO=$(ip -o link show | awk -F': ' '{sub(/@.*/,"",$2); print $2}' | grep -vx -e lo -e "$KULSO" | head -1)
echo "Külső kártya: $KULSO · belső kártya: $BELSO"
[ -z "$KULSO" ] || [ -z "$BELSO" ] && { echo 'HIBA: két kártya kell (0. lépés), és a kézi konzolsorok'; exit 1; }

# Háttérfrissítés ki. Ha éppen fut, szabályosan leáll (a megkezdett csomagot befejezi) - megvárjuk, különben fogja az apt-ot
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
for i in $(seq 120); do pgrep unattended-upgr >/dev/null || break; echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done
pgrep -a unattended-upgr || echo 'Háttérfrissítés: NEM FUT'

# A telepítő netplan fájljai félre, a cloud-init ne írja vissza őket
mkdir -p /root/netplan-mentes /etc/cloud/cloud.cfg.d
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
echo 'preserve_hostname: true'     > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg

cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KULSO:
      dhcp4: false
      dhcp6: false
      addresses: [$KULSO_IP/24]
      routes:
        - to: default
          via: $KULSO_GW
      nameservers:
        addresses: [$DNS]
    $BELSO:
      dhcp4: false
      dhcp6: false
      addresses: [$BELSO_IP/24]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 3
resolvectl revert "$KULSO"           # a konzolon kézzel beírt DNS törlése: az erősebb, mint a netplan

# Gépnév, időzóna, apt csak IPv4-en, jelszavas SSH
hostnamectl set-hostname $NEV
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV.$TARTOMANY $NEV/" /etc/hosts
timedatectl set-timezone Europe/Budapest
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf
sshd -t && systemctl restart ssh

# Új lemez: GPT, egy partíció, ext4, Home címke, beépített felhasználói kvóta
if ! grep -q " $CSATOL " /etc/fstab; then
    BAJT=$((MERET_GB * 1024 * 1024 * 1024))
    L=/dev/$(lsblk -dbn -o NAME,SIZE,TYPE | awk -v s=$BAJT '$2 == s && $3 == "disk" {print $1; exit}')
    [ "$L" = "/dev/" ] && { echo "HIBA: nincs $MERET_GB GB-os lemez (0. lépés)"; exit 1; }
    echo "Az új lemez: $L"
    wipefs -a -q $L
    printf 'label: gpt\n,,L\n' | sfdisk -q --wipe always $L
    udevadm settle
    mkfs.ext4 -F -q -L $CIMKE -O quota -E quotatype=usrquota ${L}1
    mkdir -p $CSATOL
    echo "LABEL=$CIMKE $CSATOL ext4 defaults,nofail,usrquota 0 2" >> /etc/fstab
    systemctl daemon-reload
    mount -a
fi

# Ellenőrzés
ip -4 -br addr                       # eth0 192.168.10.1/24 · eth1 10.200.20.1/24
ip route | grep default              # default via 192.168.10.254
hostnamectl --static                 # vizsga2
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS | grep $CIMKE   # 20G ext4 Home /mnt/E
ping -c 2 -W 2 8.8.8.8               # 2 received
