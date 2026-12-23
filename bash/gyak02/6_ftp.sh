#!/bin/bash
# 6_ftp.sh - ProFTPD: 21-es port névtelen (csak az Upload írható), 2100-as port csak tanárok, SSL is (28-29. pont)
# Másodszor is futtatható: a vizsga.conf-ot felülírja.
# Egy proftpd két "webhellyel": a fő szerver (21) + egy VirtualHost (2100). Saját beállítás: /etc/proftpd/conf.d/vizsga.conf

# ===== VÁLTOZÓK =====
FTP='/mnt/W/FTP'
IP='192.168.10.1'
PASV_TOL=50000                       # passzív adatportok
PASV_IG=50100
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
# proftpd-mod-crypto: ebben van a mod_tls (SSL/TLS) - a 26.04-en külön csomag, a proftpd-core nem hozza
apt-get -y -q -o DPkg::Lock::Timeout=300 install proftpd-core proftpd-mod-crypto acl curl

# A névtelen belépés felhasználója: ftp (ha a csomag nem hozta létre)
id ftp >/dev/null 2>&1 || useradd -r -d /srv/ftp -s /usr/sbin/nologin ftp

# Jogok (22. pont folytatása): az ftp felhasználó olvassa a 21Anon-t, az Upload-ba írhat; a tanárok írják a 2100Tanarok-at
setfacl -R    -m u::rwx,g::rwx,o::---,u:ftp:r-x $FTP/21Anon
setfacl -R -d -m u::rwx,g::rwx,o::---,u:ftp:r-x $FTP/21Anon
setfacl       -m u:ftp:rwx $FTP/21Anon/Upload
setfacl    -d -m u:ftp:rwx $FTP/21Anon/Upload
setfacl       -m g:tanarok:rwx $FTP/2100Tanarok
setfacl    -d -m g:tanarok:rwx $FTP/2100Tanarok
setfacl       -m g:tanarok:--x $FTP                  # a tanárok és a névtelen (ftp) átléphetnek az FTP mappán
setfacl       -m u:ftp:--x     $FTP                  # (--x = csak átlépés, listázni nem tudják)

# A tanúsítvány másolata a proftpd saját mappájába: a 26.04-en az AppArmor-profil (/etc/apparmor.d/proftpd)
# a proftpd-nek csak a /etc/proftpd alól engedi a kulcsot olvasni (a /etc/ssl/private-ból "Permission denied")
mkdir -p /etc/proftpd/ssl
cp /etc/ssl/certs/vizsga.crt /etc/proftpd/ssl/vizsga.crt
cp /etc/ssl/private/vizsga.key /etc/proftpd/ssl/vizsga.key
chmod 600 /etc/proftpd/ssl/vizsga.key

# AppArmor: a 26.04-en a proftpd profilja csak a szokásos helyeket engedi (/srv/ftp, saját mappák) -
# a saját kiegészítés helye /etc/apparmor.d/local/proftpd (a profil beolvassa, frissítés nem írja felül)
printf '%s\n' "$FTP/ r," "$FTP/** rwkl," > /etc/apparmor.d/local/proftpd
apparmor_parser -r /etc/apparmor.d/proftpd

cat > /etc/proftpd/conf.d/vizsga.conf <<VEGE2
<IfModule !mod_tls.c>
  LoadModule mod_tls.c
</IfModule>

PassivePorts $PASV_TOL $PASV_IG

# 28) FTP21Anon: 21-es port, névtelen, olvasni mindenhol, írni csak az Upload-ba
<Anonymous $FTP/21Anon>
  User              ftp
  Group             nogroup
  UserAlias         anonymous ftp
  RequireValidShell off
  MaxClients        10
  <Directory *>
    <Limit WRITE>
      DenyAll
    </Limit>
  </Directory>
  <Directory Upload>
    <Limit STOR>
      AllowAll
    </Limit>
  </Directory>
</Anonymous>

# 29) FTP2100Tanarok: 2100-as port, csak a tanarok csoport, a saját mappájukba zárva, SSL is (nem kötelező)
<VirtualHost $IP>
  ServerName        "FTP2100Tanarok"
  Port              2100
  DefaultRoot       $FTP/2100Tanarok
  RequireValidShell off
  AllowOverwrite    on
  Umask             007 007
  PassivePorts      $PASV_TOL $PASV_IG
  <Limit LOGIN>
    AllowGroup tanarok
    DenyAll
  </Limit>
  TLSEngine                on
  TLSRequired              off
  TLSProtocol              TLSv1.2 TLSv1.3
  TLSRSACertificateFile    /etc/proftpd/ssl/vizsga.crt
  TLSRSACertificateKeyFile /etc/proftpd/ssl/vizsga.key
  TLSOptions               NoSessionReuseRequired
  TLSLog                   /var/log/proftpd/tls.log
</VirtualHost>
VEGE2

ls -l /etc/proftpd/ssl/                # vizsga.crt, vizsga.key
proftpd -t                           # a beállítás ellenőrzése: "Syntax check complete"
systemctl restart proftpd

# Ellenőrzés
sleep 2
ss -tlnp | grep proftpd                                             # :21 és :2100
curl -sS --list-only ftp://localhost/                               # Download, Upload
curl -sS --list-only --user tanar1:Password123 ftp://$IP:2100/      # üres lista, hiba nélkül
