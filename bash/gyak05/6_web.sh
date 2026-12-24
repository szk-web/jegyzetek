#!/bin/bash
# 6_web.sh - SZERVER: Apache: alapoldal + marketing.vizsga.local (név alapú webhely, Név;Dátum) + DNS CNAME

# ===== VÁLTOZÓK =====
TARTOMANY='vizsga.local'
SZERVER='vizsga2'
OLDAL='marketing'                    # marketing.vizsga.local
MAPPA='/var/www/marketingoldal'
NEV='Szili Kinga'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -q -o DPkg::Lock::Timeout=300 update
apt-get -y -q -o DPkg::Lock::Timeout=300 install apache2 curl

# A weboldal: Név;Dátum
mkdir -p $MAPPA
echo "$NEV;$(date +%Y.%m.%d)" > $MAPPA/index.html

# Név alapú webhely: ugyanaz a 80-as port, a kért név (ServerName) dönti el, melyik oldal jön
cat > /etc/apache2/sites-available/$OLDAL.conf <<VEGE2
<VirtualHost *:80>
    ServerName $OLDAL.$TARTOMANY
    DocumentRoot $MAPPA
    <Directory $MAPPA>
        Require all granted
    </Directory>
</VirtualHost>
VEGE2
echo "ServerName $SZERVER.$TARTOMANY" > /etc/apache2/conf-available/nev.conf
a2enconf -q nev
a2ensite -q $OLDAL
apache2ctl configtest
systemctl restart apache2

# DNS: CNAME marketing -> vizsga2, és nagyobb sorozatszám (különben a bind9 nem veszi észre a változást)
ZONA=/etc/bind/db.$TARTOMANY
grep -q "^$OLDAL " $ZONA || echo "$OLDAL IN CNAME $SZERVER" >> $ZONA
REGI=$(grep -oE '[0-9]{10}' $ZONA | head -1)
sed -i "s/$REGI/$((REGI + 1))/" $ZONA
named-checkzone $TARTOMANY $ZONA
systemctl restart named
sleep 2

# Ellenőrzés
ls /etc/apache2/sites-enabled                      # 000-default.conf marketing.conf
dig +short @127.0.0.1 $OLDAL.$TARTOMANY            # vizsga2.vizsga.local. + 10.200.20.1
curl -sS -o /dev/null -w 'localhost: %{http_code}\n' http://localhost      # 200 (alapoldal)
curl -sS http://$OLDAL.$TARTOMANY                  # Szili Kinga;2026.12.24
