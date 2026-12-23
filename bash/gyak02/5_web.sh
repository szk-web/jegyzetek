#!/bin/bash
# 5_web.sh - /mnt/W mappák, webadmin, Apache: X80 / X443 / X800 weboldalak (20-27. pont)
# Az IIS helyett Apache (apache2); a webhely = egy .conf fájl a sites-available mappában.

# ===== VÁLTOZÓK =====
WWW='/mnt/W/WWW'
FTP='/mnt/W/FTP'
JELSZO='Password123'
NEV='Szili Kinga'
IP='192.168.10.1'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install apache2 acl curl openssl

# 20) Mappák
mkdir -p $WWW/80 $WWW/443 $WWW/800 $FTP/21Anon/Download $FTP/21Anon/Upload $FTP/2100Tanarok

# 21) webadminok csoport, webadmin felhasználó
groupadd -f webadminok
id webadmin >/dev/null 2>&1 || useradd -m -s /bin/bash -G webadminok webadmin
echo "webadmin:$JELSZO" | chpasswd

# 22) Jogok: a webadminok teljes jog, a webszerver (www-data) olvas, más semmi
chown -R root:webadminok $WWW $FTP
chmod 2770 $WWW $FTP
setfacl -R    -m u::rwx,g::rwx,o::---,u:www-data:r-x $WWW
setfacl -R -d -m u::rwx,g::rwx,o::---,u:www-data:r-x $WWW

# Önaláírt tanúsítvány (https, FTP SSL): -subj = a kérdéseket (ország, név...) nem kérdezi
# A szabványos helyre: /etc/ssl/certs (tanúsítvány), /etc/ssl/private (kulcs)
openssl req -x509 -nodes -newkey rsa:2048 -days 365 -subj "/CN=szerver" \
    -addext "subjectAltName=DNS:szerver,IP:$IP" \
    -keyout /etc/ssl/private/vizsga.key -out /etc/ssl/certs/vizsga.crt 2>/dev/null
chmod 600 /etc/ssl/private/vizsga.key

# 25) X80: http, 80-as port, személyes adatok
cat > $WWW/80/index.html <<VEGE2
<!DOCTYPE html><html><head><meta charset="utf-8"><title>X80</title></head><body>
<h1>$NEV</h1><p>Rendszergazda tanuló</p><p>Vizsgafeladat: X80 weboldal</p>
</body></html>
VEGE2
# 26) X443: https, 443-as port, mai órarend táblázatban
cat > $WWW/443/index.html <<VEGE2
<!DOCTYPE html><html><head><meta charset="utf-8"><title>X443</title></head><body>
<h1>Mai órarend</h1>
<table border="1"><tr><th>Idő</th><th>Tantárgy</th></tr>
<tr><td>9:00-12:00</td><td>Linux</td></tr>
<tr><td>13:00-16:00</td><td>Hálózatok</td></tr></table>
</body></html>
VEGE2
# 27) X800: http a 800-as porton + https a 8443-ason
echo "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body><h1>X800 - $NEV</h1></body></html>" > $WWW/800/index.html

# Webhelyek (a mappát engedélyezni kell: Require all granted - különben 403 Forbidden)
cat > /etc/apache2/sites-available/x80.conf <<VEGE2
<VirtualHost *:80>
    DocumentRoot $WWW/80
    <Directory $WWW/80>
        Require all granted
    </Directory>
</VirtualHost>
VEGE2
cat > /etc/apache2/sites-available/x443.conf <<VEGE2
<VirtualHost *:443>
    DocumentRoot $WWW/443
    SSLEngine on
    SSLCertificateFile    /etc/ssl/certs/vizsga.crt
    SSLCertificateKeyFile /etc/ssl/private/vizsga.key
    <Directory $WWW/443>
        Require all granted
    </Directory>
</VirtualHost>
VEGE2
cat > /etc/apache2/sites-available/x800.conf <<VEGE2
<VirtualHost *:800>
    DocumentRoot $WWW/800
    <Directory $WWW/800>
        Require all granted
    </Directory>
</VirtualHost>
<VirtualHost *:8443>
    DocumentRoot $WWW/800
    SSLEngine on
    SSLCertificateFile    /etc/ssl/certs/vizsga.crt
    SSLCertificateKeyFile /etc/ssl/private/vizsga.key
    <Directory $WWW/800>
        Require all granted
    </Directory>
</VirtualHost>
VEGE2

# Új portok a ports.conf-ba (ha még nincsenek benne)
grep -q '^Listen 800$'  /etc/apache2/ports.conf || echo 'Listen 800'  >> /etc/apache2/ports.conf
grep -q '^Listen 8443$' /etc/apache2/ports.conf || echo 'Listen 8443' >> /etc/apache2/ports.conf

# 24) Az alapértelmezett webhely ki, a sajátok be, ssl modul be
a2dissite -q 000-default
a2enmod -q ssl
a2ensite -q x80 x443 x800
apache2ctl configtest
systemctl restart apache2

# Ellenőrzés
ls /etc/apache2/sites-enabled                      # x443.conf x80.conf x800.conf
ss -tlnp | grep apache2                            # :80 :443 :800 :8443
curl -sS http://localhost
curl -sS -k https://localhost
curl -sS http://localhost:800
curl -sS -k https://localhost:8443
