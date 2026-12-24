#!/bin/bash
# 4_kliens.sh - KLIENS: DHCP tartósan, gépnév (kliens-01), névfeloldás, Tananyagok csatolása, jogok próbája

# ===== VÁLTOZÓK =====
NEV='kliens-01'
TARTOMANY='suli.local'
SZERVER="dc-suli-01.$TARTOMANY"
CNAME="oktatas.$TARTOMANY"
TANAR='tanar01';  TANARJELSZO='Tanar2026!'
DIAK='diak01';    DIAKJELSZO='Diak2026!'
UJJELSZO='Diak2026!uj'               # erre cseréli diak01 az első belépéskor
MEGOSZT='Tananyagok'
HELYI='vizsga-kliens'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
KARTYA=$(ip route show default | awk '{print $5; exit}')

# Háttérfrissítés ki. Ha éppen fut, szabályosan leáll (a megkezdett csomagot befejezi) - megvárjuk, különben fogja az apt-ot
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
pkill -TERM unattended-upgr
for i in $(seq 120); do pgrep unattended-upgr >/dev/null || break; echo 'Háttérfrissítés: még fut, várok...'; sleep 5; done
pgrep -a unattended-upgr || echo 'Háttérfrissítés: NEM FUT'

# DHCP tartósan; use-domains: a DHCP-től kapott suli.local keresési tartomány is legyen (különben a .local nem oldódik fel)
mkdir -p /root/netplan-mentes /etc/cloud/cloud.cfg.d
mv /etc/netplan/*.yaml /root/netplan-mentes/ 2>/dev/null
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
echo 'preserve_hostname: true'     > /etc/cloud/cloud.cfg.d/99-vizsga-hostname.cfg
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
hostnamectl set-hostname $NEV        # előbb a név: a DHCP-bérletben már ez szerepel
sed -i "s/^127.0.1.1.*/127.0.1.1 $NEV.$TARTOMANY $NEV/" /etc/hosts
netplan apply
sleep 5
timedatectl set-timezone Europe/Budapest
echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-csak-ipv4

echo '== Név, DHCP, DNS, internet =='
hostname -f                                        # kliens-01.suli.local
ip -4 -br addr show $KARTYA                        # 172.16.10.100-200 között
ip route | grep default                            # default via 172.16.10.254 ... proto dhcp
resolvectl status $KARTYA | grep -E 'DNS Servers|DNS Domain'
resolvectl query $CNAME | head -2                  # oktatas.suli.local: 172.16.10.1 (dc-suli-01.suli.local)
ping -c 2 -W 2 8.8.8.8

apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install cifs-utils smbclient sshpass expect

echo '== Kötelező jelszócsere az első belépéskor (diak01) =='
cat > /root/csere.exp <<'VEGE2'
# expect: egy program kérdéseire válaszol (ssh: jelszó, régi jelszó, új jelszó kétszer)
set timeout 20
lassign $argv felh regi uj gep
log_user 0
spawn ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o PubkeyAuthentication=no $felh@$gep
expect {
    -re "(must change|expired|required)\[^\n\]*" { puts "a szerver üzenete: [string trim $expect_out(0,string)]"; exp_continue }
    -nocase -re "(current|old) password: *$"     { send "$regi\r"; exp_continue }
    -nocase -re "retype new password: *$"        { send "$uj\r"; exp_continue }
    -nocase -re "new password: *$"               { send "$uj\r"; exp_continue }
    -nocase -re "password: *$"                   { send "$regi\r"; exp_continue }
    "updated successfully"                       { puts "jelszócsere: SIKERES"; exp_continue }
    -re {\$ $}                                   { puts "nem kért jelszócserét"; send "exit\r"; exp_continue }
    "Permission denied"                          { puts "már nem a kezdeti jelszó él (korábban lecserélve)" }
    timeout                                      { puts "HIBA: időtúllépés" }
    eof                                          { }
}
VEGE2
expect /root/csere.exp $DIAK "$DIAKJELSZO" "$UJJELSZO" $SZERVER
SSHO='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o NumberOfPasswordPrompts=1 -o PubkeyAuthentication=no'
sshpass -p "$UJJELSZO" ssh $SSHO $DIAK@$SZERVER 'echo "$USER bent az új jelszóval: $(hostname)"' || echo "$DIAK: NEM léphet be"

echo "== $MEGOSZT csatolása ($TANAR): /mnt/$MEGOSZT, újraindítás után is =="
printf 'username=%s\npassword=%s\n' "$TANAR" "$TANARJELSZO" > /root/.smb-tanar
chmod 600 /root/.smb-tanar
mkdir -p /mnt/$MEGOSZT
grep -q " /mnt/$MEGOSZT " /etc/fstab || echo "//$SZERVER/$MEGOSZT /mnt/$MEGOSZT cifs credentials=/root/.smb-tanar,uid=$HELYI,gid=$HELYI,iocharset=utf8,_netdev,nofail 0 0" >> /etc/fstab
systemctl daemon-reload
mount -a
df -h -t cifs
echo "lecke $(date)" > /mnt/$MEGOSZT/lecke1.txt && echo 'tanar01: írás OK'

echo "== $DIAK: olvashat, de nem írhat =="
echo proba > /tmp/diak.txt
smbclient //$SZERVER/$MEGOSZT -U "$DIAK%$DIAKJELSZO" -c 'ls'                                 # olvassel.txt, lecke1.txt
smbclient //$SZERVER/$MEGOSZT -U "$DIAK%$DIAKJELSZO" -c 'get olvassel.txt /tmp/olvassel.txt' 2>/dev/null; cat /tmp/olvassel.txt
smbclient //$SZERVER/$MEGOSZT -U "$DIAK%$DIAKJELSZO" -c 'put /tmp/diak.txt diak.txt' 2>&1 | tail -1   # NT_STATUS_ACCESS_DENIED
echo '== diak02: amíg nem cserélt jelszót, a megosztás sem engedi be =='
smbclient //$SZERVER/$MEGOSZT -U "diak02%$DIAKJELSZO" -c 'ls' 2>&1 | tail -1                   # NT_STATUS_PASSWORD_MUST_CHANGE
