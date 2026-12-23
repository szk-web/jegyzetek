#!/bin/bash
# 7_kliens_ip.sh - KLIENS: új IP a belső hálóra (172.16.20.120, átjáró és DNS a szerver), utána leáll (4.2 pont)
# Még a régi hálón fut (192.168.10.10): a beállítást csak beírja, NEM alkalmazza - a gép leáll,
# a gazdagépen átkötjük a Belso switch-re, és induláskor már az új címmel jön fel.

# ===== VÁLTOZÓK =====
IP='172.16.20.120'
GW='172.16.20.1'
DNS='172.16.20.1'
TARTOMANY='szk26.hu'
# ====================

KARTYA=$(ip -o link show | awk -F': ' '$2 != "lo" {print $2; exit}')
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: false
      dhcp6: false
      addresses: [$IP/24]
      routes:
        - to: default
          via: $GW
      nameservers:
        addresses: [$DNS]
        search: [$TARTOMANY]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml

# A Gyak1 csatolásai a régi szerver címre mutatnak - kikapcsoljuk őket (megjegyzés lesz belőlük)
sed -i '/192\.168\.10\.1\//s/^/#/' /etc/fstab

cat /etc/netplan/01-vizsga.yaml
grep 192.168.10.1 /etc/fstab
echo 'Leállás 5 mp múlva...'
sleep 5
poweroff
