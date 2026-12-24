#!/bin/bash
# 6_kliens.sh - KLIENS: DHCP tartósan, gépnév, H: és K: csatolása dolgos.marton nevében, minden próba
# H: = /mnt/H (a home mappája) · K: = /mnt/K (Közös) - fstab, újraindítás után is visszajön

# ===== VÁLTOZÓK =====
NEV='kliens'
SZERVER='vizsga.modulzaro.local'
FELH='dolgos.marton'
JELSZO='Vizsga2019'
HELYI='vizsga-kliens'                # neki lesz írható a csatolt mappa
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
KARTYA=$(ip route show default | awk '{print $5; exit}')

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
ip -4 -br addr show $KARTYA                        # 172.16.10.20-50 között, nem .44
ip route | grep default                            # default via 172.16.10.1 ... proto dhcp
resolvectl status $KARTYA | grep -E 'DNS Servers|DNS Domain'
getent hosts $SZERVER                              # 172.16.10.1
getent ahostsv4 bme.hu | head -1                   # külső név a továbbítón át
ping -c 2 -W 2 8.8.8.8

apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install cifs-utils smbclient sshpass

echo "== H: és K: csatolása ($FELH) =="
printf 'username=%s\npassword=%s\n' "$FELH" "$JELSZO" > /root/.smb-dolgozo
chmod 600 /root/.smb-dolgozo
mkdir -p /mnt/H /mnt/K
OPC="credentials=/root/.smb-dolgozo,uid=$HELYI,gid=$HELYI,iocharset=utf8,_netdev,nofail"
grep -q ' /mnt/H ' /etc/fstab || echo "//$SZERVER/$FELH /mnt/H cifs $OPC 0 0" >> /etc/fstab
grep -q ' /mnt/K ' /etc/fstab || echo "//$SZERVER/Kozos /mnt/K cifs $OPC 0 0" >> /etc/fstab
systemctl daemon-reload
mount -a
df -h -t cifs                                      # /mnt/H Size 300M (a kvóta!) · /mnt/K
echo "home $(date)"  > /mnt/H/sajat.txt && echo 'H: írás OK'
echo "kozos $(date)" > /mnt/K/kozos.txt && echo 'K: írás OK'

echo '== Kvóta: 310 MB nem fér a 300 MB-ba =='
dd if=/dev/zero of=/mnt/H/nagy.bin bs=1M count=310 conv=fsync status=none && echo 'HIBA: engedte' || echo 'Kvóta: NEM ENGEDI (helyes)'
rm -f /mnt/H/nagy.bin

echo '== Más home mappájába nem léphet be =='
smbclient //$SZERVER/szorgos.mariann -U $FELH%$JELSZO -c 'ls' 2>&1 | tail -1    # NT_STATUS_ACCESS_DENIED

echo '== Belépés a szerverre (hétköznap 6-21) =='
SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
sshpass -p $JELSZO ssh $SSHO $FELH@$SZERVER 'date "+bent: %A %H:%M"; pwd' || echo "$FELH: NEM léphet be most"
