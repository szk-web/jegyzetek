#!/bin/bash
# 1_halozat_nat.sh - SZERVER (gw-dc-01): külső kártya DHCP-vel, belső kártya fix címmel, útválasztás + NAT. Újra is futtatható.

# ===== VÁLTOZÓK =====
NEV='gw-dc-01'
TARTOMANY='biztonsag.local'
BELSO_IP='172.20.0.1/24'
BELSO_HALO='172.20.0.0/24'            # innen mehet ki forgalom az internetre
IDOZONA='Europe/Budapest'
# ====================

# Háttérfrissítés ki (különben fogja az apt-ot): ha éppen fut, megvárjuk
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
while pgrep unattended-upgr >/dev/null; do echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done

# A két kártya: a külső az, amelyiken az internet (az alapértelmezett útvonal) van, a belső a másik
KULSO=$(ip route show default | awk '{print $5; exit}')
BELSO=$(ip -o link show | awk -F': ' '{sub(/@.*/,"",$2); print $2}' | grep '^e' | grep -vx "$KULSO" | head -1)
echo "Külső kártya: $KULSO · belső kártya: $BELSO"
[ -z "$KULSO" ] || [ -z "$BELSO" ] && { echo 'HIBA: két kártya kell (0. lépés), és a kézi sorok (1.1)'; exit 1; }

# Gépnév, időzóna, apt csak IPv4-en, SSH jelszóval is
mkdir -p /etc/cloud/cloud.cfg.d /root/netplan-mentes
echo 'preserve_hostname: true' > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
hostnamectl set-hostname "$NEV"
sed -i '/^127\.0\.1\.1/d' /etc/hosts
echo "127.0.1.1 $NEV.$TARTOMANY $NEV" >> /etc/hosts
timedatectl set-timezone "$IDOZONA"
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/10-vizsga.conf

# Hálózat tartósan: a külső DHCP-s marad (de a DNS-t nem onnan veszi), a belső fix címet kap, átjáró nélkül
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KULSO:
      dhcp4: true
      dhcp4-overrides: {use-dns: false}
      nameservers:
        addresses: [8.8.8.8]
        search: [$TARTOMANY]
    $BELSO:
      dhcp4: false
      addresses: [$BELSO_IP]
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 8
resolvectl revert "$KULSO"            # a konzolon kézzel beírt DNS törlése
sshd -t && systemctl restart ssh

# Útválasztás (csomagtovábbítás a két kártya között) + NAT a belső hálónak
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-router.conf
sysctl -q --system
cat > /etc/nftables.conf <<VEGE2
#!/usr/sbin/nft -f
flush ruleset
table ip nat {
    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        ip saddr $BELSO_HALO oifname "$KULSO" masquerade
    }
}
VEGE2
systemctl enable -q nftables
systemctl restart nftables

echo '== ELLENŐRZÉS =='
hostname -f                           # a gép teljes neve
ip -4 -br addr | grep -v '^lo'        # külső: DHCP-s cím · belső: 172.20.0.1/24
ip route | grep default               # default via ... proto dhcp
sysctl net.ipv4.ip_forward            # = 1
nft list table ip nat | grep masquerade
timedatectl | grep 'Time zone'
ping -c 2 -W 2 8.8.8.8 | grep received     # 2 received
