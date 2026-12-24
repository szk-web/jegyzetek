#!/bin/bash
# 8_kliens.sh - KLIENS: DHCP tartósan, gépnév, H: és K: csatolása kiss.attila nevében, minden próba
# H: = /mnt/H (a home mappája) · K: = /mnt/K (Közös) - fstab, újraindítás után is visszajön

# ===== VÁLTOZÓK =====
NEV='kliens'
TARTOMANY='vizsga.local'
SZERVER="vizsga2.$TARTOMANY"
FELH='kiss.attila'                   # Sales: 150 MB kvóta, nem böngészhet
MASIK='nagy.peter'                   # Marketing: böngészhet, számológép az asztalon
JELSZO='A123456a@'
HELYI='vizsga-kliens'                # neki lesz írható a csatolt mappa
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
KARTYA=$(ip route show default | awk '{print $5; exit}')

# Háttérfrissítés ki. Ha éppen fut, szabályosan leáll (a megkezdett csomagot befejezi) - megvárjuk, különben fogja az apt-ot
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
for i in $(seq 120); do pgrep unattended-upgr >/dev/null || break; echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done
pgrep -a unattended-upgr || echo 'Háttérfrissítés: NEM FUT'

# DHCP tartósan (a netplan set fájlja helyett egy saját), a cloud-init ne írja vissza a régit
mkdir -p /root/netplan-mentes /etc/cloud/cloud.cfg.d
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
echo 'preserve_hostname: true'     > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
# use-domains: a DHCP-től kapott tartománynevet is használja - enélkül a .local végű neveket nem a DNS-től kérdezi
cat > /etc/netplan/01-vizsga.yaml <<VEGE2
network:
  version: 2
  ethernets:
    $KARTYA:
      dhcp4: true
      dhcp4-overrides:
        use-domains: true
VEGE2
chmod 600 /etc/netplan/01-vizsga.yaml
netplan apply
sleep 5
hostnamectl set-hostname $NEV
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV/" /etc/hosts
timedatectl set-timezone Europe/Budapest
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4

echo '== DHCP, DNS, internet =='
ip -4 -br addr show $KARTYA                        # 10.200.20.100-150 között, nem .120-.130
ip route | grep default                            # default via 10.200.20.1 ... proto dhcp
resolvectl status $KARTYA | grep -E 'DNS Servers|DNS Domain'
getent hosts $SZERVER                              # 10.200.20.1
getent ahostsv4 bme.hu | head -1                   # külső név a továbbítón át
ping -c 2 -W 2 8.8.8.8

apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install cifs-utils smbclient sshpass curl ufw

echo '== Tűzfal a kliensen is (a tartományi GPO mindenhol bekapcsolja) =='
ufw allow 22/tcp                                   # előbb az SSH engedélyezése, utána a bekapcsolás
ufw --force enable
ufw status | grep -E 'Status|ALLOW'              # active · 22/tcp ALLOW

echo '== Weboldalak =='
curl -s http://$SZERVER | grep -i '<title>'        # az Apache alapoldala
curl -s http://marketing.$TARTOMANY                # Szili Kinga;2026.12.24

echo "== H: és K: csatolása ($FELH) =="
printf 'username=%s\npassword=%s\n' "$FELH" "$JELSZO" > /root/.smb-dolgozo
chmod 600 /root/.smb-dolgozo
mkdir -p /mnt/H /mnt/K
OPC="credentials=/root/.smb-dolgozo,uid=$HELYI,gid=$HELYI,iocharset=utf8,_netdev,nofail"
grep -q ' /mnt/H ' /etc/fstab || echo "//$SZERVER/$FELH /mnt/H cifs $OPC 0 0" >> /etc/fstab
grep -q ' /mnt/K ' /etc/fstab || echo "//$SZERVER/Kozos /mnt/K cifs $OPC 0 0" >> /etc/fstab
systemctl daemon-reload
mount -a
df -h -t cifs                                      # /mnt/H Size 150M (a kvóta!) · /mnt/K
echo "home $(date)"  > /mnt/H/sajat.txt && echo 'H: írás OK'
echo "kozos $(date)" > /mnt/K/kozos.txt && echo 'K: írás OK'

echo '== Kvóta: 160 MB nem fér a 150 MB-ba =='
dd if=/dev/zero of=/mnt/H/nagy.bin bs=1M count=160 conv=fsync status=none && echo 'HIBA: engedte' || echo 'Kvóta: NEM ENGEDI (helyes)'
rm -f /mnt/H/nagy.bin

echo '== Más home mappájába nem léphet be =='
smbclient //$SZERVER/$MASIK -U $FELH%$JELSZO -c 'ls' 2>&1 | tail -1    # NT_STATUS_ACCESS_DENIED

echo '== Belépés a szerverre (hétköznap 8-22), böngészés =='
SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
for f in $FELH $MASIK; do
    sshpass -p $JELSZO ssh $SSHO $f@$SZERVER 'date "+$USER bent: %A %H:%M"
        curl -s -o /dev/null -m 5 http://localhost && echo "böngészés: IGEN" || echo "böngészés: TILTVA"
        [ -d Desktop ] && ls Desktop; true' || echo "$f: NEM léphet be most"
done
