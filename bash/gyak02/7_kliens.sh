#!/bin/bash
# 7_kliens.sh - KLIENS: kvóta próba a TanarIr-en tanar2-vel (14.) | weboldalak (25-27.) | FTP (28-29.)

# ===== VÁLTOZÓK =====
SZERVER='192.168.10.1'
JELSZO='Password123'
# ====================

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get -y -q -o DPkg::Lock::Timeout=300 install smbclient curl

cd /tmp
head -c 5000000 /dev/zero > tanar2_5mb.bin
head -c 8000000 /dev/zero > tanar2_8mb.bin
echo proba > feltolt.txt

echo '== 14) TanarIr: tanar2 - 5 MB sikerül, 8 MB már nem (13 MB > 10 MB) =='
smbclient //$SZERVER/TanarIr -U tanar2%$JELSZO -c 'put tanar2_5mb.bin; put tanar2_8mb.bin; ls'
echo '== TanarIr: diak1 - nem tanár, be sem léphet =='
smbclient //$SZERVER/TanarIr -U diak1%$JELSZO -c 'ls'

echo '== 25-27) Weboldalak =='
curl -sS http://$SZERVER                             # X80: személyes adatok
curl -sS -k https://$SZERVER                         # X443: órarend (-k: önaláírt tanúsítvány)
curl -sS http://$SZERVER:800                         # X800 http
curl -sS -k https://$SZERVER:8443                    # X800 https

echo '== 28) FTP21Anon (névtelen) =='
curl -sS --list-only ftp://$SZERVER/                                         # Download, Upload
curl -sS -T feltolt.txt ftp://$SZERVER/Upload/ && echo 'Upload: OK'
curl -sS -T feltolt.txt ftp://$SZERVER/Download/ || echo 'Download: NEM ENGEDI (helyes)'
echo '== 29) FTP2100Tanarok =='
curl -sS -T feltolt.txt --user tanar1:$JELSZO ftp://$SZERVER:2100/ && echo 'tanar1 feltölt: OK'
curl -sS --list-only --ssl-reqd -k --user tanar1:$JELSZO ftp://$SZERVER:2100/   # SSL-lel: feltolt.txt
curl -sS --list-only --user diak1:$JELSZO ftp://$SZERVER:2100/ || echo 'diak1: NEM ENGEDI (helyes)'
