#!/bin/bash
# aws-proba.sh (2026-12-30 / 2): az AWS-jegyzet sablonjai egymás után, az igazi AWS-en. Learner Lab, CloudShell. Nem kérdez semmit.
# bash aws-proba.sh 1   = gépek, lemez, tároló, függvény (kb. 15 perc)
# bash aws-proba.sh 2   = NAT, terheléselosztó, adatbázis (kb. 30 perc)
# bash aws-proba.sh 3   = a javított lemezes rész, a leadandó (leszűkített) szkriptekkel (kb. 7 perc)
# Minden neve proba-val kezdődik, a végén mindet törli. Máshoz nem nyúl.
RESZ=${1:-1}; case $RESZ in 1|2|3) ;; *) RESZ=1;; esac
export AWS_PAGER='' AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1
aws sts get-caller-identity --query Account --output text >/dev/null || { echo 'NEM VAGY BELEPVE: Learner Lab, Start Lab, majd uj CloudShell.'; exit 1; }
M=~/aws-proba-$RESZ; rm -rf "$M"; mkdir -p "$M/adat/al" && cd "$M" || exit 1
KI="$M/aws-proba-eredmeny-$RESZ.txt"; OK=0; ROSSZ=''; KEZD=$(date +%s)
echo 'elso sor' > adat/feljegyzes.txt; echo masik > 'adat/al/ket szo.txt'
printf '#!/bin/bash\necho sajat > /root/sajat.txt\n' > telepit.sh
printf 'def handler(event, context):\n    return "sajat"\n' > kod.py
printf "CREATE TABLE IF NOT EXISTS vevok (id INT AUTO_INCREMENT PRIMARY KEY, nev VARCHAR(50));\nINSERT INTO vevok (nev) VALUES ('Kovács Éva'), ('Őri Ödön');\n" > bolt.sql
fut(){   # név, majd a naplóban keresett szövegek
    local n=$1 t=$(date +%s) baj='' s; shift
    printf '%s  %-16s ' "$(date +%H:%M:%S)" "$n"; bash "$n.sh" > "$n.log" 2>&1 < /dev/null
    baj=$(grep -E 'An error occurred|aws: error|Unable to|Waiter |NEM JÖTT LÉTRE|NINCS |NEM FUT|syntax error|command not found|Permission denied|timed out|Connection refused|Could not' "$n.log" | head -5)
    for s in "$@"; do grep -qF -- "$s" "$n.log" || baj+=$'\n'"nincs a kimenetben: $s"; done
    if [ -z "$baj" ]; then echo "OK    $(( $(date +%s) - t )) mp"; OK=$((OK+1)); else echo "HIBA  $(( $(date +%s) - t )) mp"; echo "$baj" | sed '/^$/d; s/^/        /'; ROSSZ+=" $n"; fi
    { echo; echo "################ $n  $([ -z "$baj" ] && echo OK || echo HIBA)"; [ -n "$baj" ] && echo "$baj"; cat "$n.log"; } >> "$KI.reszlet"
}
vege(){
    if [ $RESZ = 1 ]; then fut 99_takaritas 'Törölve: proba1' 'Hálózat törölve: proba-vpc' 'Tároló törölve'; elif [ $RESZ = 2 ]; then fut 99_takaritas 'Törölve: proba (elosztó' 'Hálózat törölve: proba-vpc'; else fut 99_takaritas 'Törölve: proba1' 'Lemez törölve: proba-adat2'; fi
    G=$(aws elbv2 describe-target-groups --names proba-tg --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null); [ -n "$G" ] && aws elbv2 delete-target-group --target-group-arn "$G" >/dev/null 2>&1
    for k in 1 2; do for g in $(aws ec2 describe-security-groups --filters 'Name=group-name,Values=proba*' --query 'SecurityGroups[].GroupId' --output text); do aws ec2 delete-security-group --group-id "$g" >/dev/null 2>&1; done; done
    { echo "AWS-PROBA 2026-12-30 / 2 - $RESZ. resz - $(date '+%Y-%m-%d %H:%M') - $(( ($(date +%s) - KEZD) / 60 )) perc"; aws --version; echo "OK: $OK   HIBA:$ROSSZ"; cat "$KI.reszlet"; } > "$KI"
    echo; echo "KESZ. OK: $OK   HIBA:${ROSSZ:- nincs}"; echo "Letoltes: Actions -> Download file -> ide masold be:  $KI"
}
if [ $RESZ = 1 ]; then
cat > 02_halozat.sh <<'PROBAVEGE'
#!/bin/bash
# 02_halozat.sh - AWS: saját hálózat (VPC): alhálózatok, internetkijárat, útvonalak. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
PROJEKT='proba'                       # minden neve ezzel kezdődik: vizsga-vpc, vizsga-nyilvanos1…
HALO='10.0.0.0/16'                    # a teljes hálózat címtartománya
NYILVANOS1='10.0.1.0/24'              # nyilvános alhálózat: innen és ide van internet
NYILVANOS2='10.0.2.0/24'             # ha második nyilvános is kell, másik zónában (terheléselosztóhoz kötelező)
BELSO1='10.0.11.0/24'                # ha belső alhálózat is kell: kívülről nem érhető el
BELSO2='10.0.12.0/24'                # ha második belső is kell, másik zónában (RDS-hez kötelező)
#NAT='igen'                           # ha a belső gépek kiléphessenek az internetre (NAT gateway, óránként pénzbe kerül!)
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni; címkék: ezekről ismeri fel később, mi a miénk
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
cimke(){ echo "ResourceType=$1,Tags=[{Key=Name,Value=$PROJEKT-$2},{Key=Projekt,Value=$PROJEKT}]"; }
# [-] A hálózat (VPC); ha már van ilyen nevű, azt használja
VPC=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$PROJEKT-vpc" --query 'Vpcs[0].VpcId' --output text)
if [ "$VPC" = None ]; then
    VPC=$(aws ec2 create-vpc --cidr-block "$HALO" --tag-specifications "$(cimke vpc vpc)" --query Vpc.VpcId --output text)
    aws ec2 wait vpc-available --vpc-ids "$VPC"
fi
aws ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-hostnames
# [-] Internetkijárat (internet gateway)
IGW=$(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC" --query 'InternetGateways[0].InternetGatewayId' --output text)
if [ "$IGW" = None ]; then
    IGW=$(aws ec2 create-internet-gateway --tag-specifications "$(cimke internet-gateway igw)" --query InternetGateway.InternetGatewayId --output text)
    aws ec2 attach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$VPC"
fi
# [-] Útvonaltáblák: a nyilvános az internetkijáratra mutat
utvonal(){
    local R; R=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC" "Name=tag:Name,Values=$PROJEKT-$1" --query 'RouteTables[0].RouteTableId' --output text)
    [ "$R" = None ] && R=$(aws ec2 create-route-table --vpc-id "$VPC" --tag-specifications "$(cimke route-table "$1")" --query RouteTable.RouteTableId --output text)
    echo "$R"
}
UT_NY=$(utvonal ut-nyilvanos)
aws ec2 create-route --route-table-id "$UT_NY" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW" >/dev/null 2>&1
# [-] Alhálózatok: név, cím, hányadik zóna, útvonaltábla
ZONA=($(aws ec2 describe-availability-zones --filters Name=state,Values=available --query 'sort(AvailabilityZones[].ZoneName)' --output text))
alhalo(){
    local S; S=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "Name=tag:Name,Values=$PROJEKT-$1" --query 'Subnets[0].SubnetId' --output text)
    [ "$S" = None ] && S=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block "$2" --availability-zone "${ZONA[$3]}" --tag-specifications "$(cimke subnet "$1")" --query Subnet.SubnetId --output text)
    aws ec2 associate-route-table --route-table-id "$4" --subnet-id "$S" >/dev/null 2>&1
    echo "$S"
}
NY1=$(alhalo nyilvanos1 "$NYILVANOS1" 0 "$UT_NY")
aws ec2 modify-subnet-attribute --subnet-id "$NY1" --map-public-ip-on-launch
# [NYILVANOS2] Második nyilvános alhálózat, másik zónában
[ -n "$NYILVANOS2" ] && NY2=$(alhalo nyilvanos2 "$NYILVANOS2" 1 "$UT_NY") && aws ec2 modify-subnet-attribute --subnet-id "$NY2" --map-public-ip-on-launch
[ -n "$BELSO1$BELSO2" ] && UT_B=$(utvonal ut-belso)
# [BELSO1] Belső alhálózat
[ -n "$BELSO1" ] && alhalo belso1 "$BELSO1" 0 "$UT_B" >/dev/null
# [BELSO2] Második belső alhálózat, másik zónában
[ -n "$BELSO2" ] && alhalo belso2 "$BELSO2" 1 "$UT_B" >/dev/null
# [NAT] NAT gateway a nyilvános alhálózatban, a belső útvonaltábla erre mutat
if [ -n "$NAT" ]; then
    N=$(aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$VPC" Name=state,Values=available,pending --query 'NatGateways[0].NatGatewayId' --output text)
    if [ "$N" = None ]; then
        IP=$(aws ec2 allocate-address --domain vpc --tag-specifications "$(cimke elastic-ip nat-ip)" --query AllocationId --output text)
        N=$(aws ec2 create-nat-gateway --subnet-id "$NY1" --allocation-id "$IP" --tag-specifications "$(cimke natgateway nat)" --query NatGateway.NatGatewayId --output text)
    fi
    aws ec2 wait nat-gateway-available --nat-gateway-ids "$N"
    aws ec2 create-route --route-table-id "$(utvonal ut-belso)" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$N" >/dev/null 2>&1
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-vpcs --vpc-ids "$VPC" --query "Vpcs[].{Nev:Tags[?Key=='Name']|[0].Value,VPC:VpcId,Cim:CidrBlock,Allapot:State}" --output table
aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" --query "sort_by(Subnets,&CidrBlock)[].{Nev:Tags[?Key=='Name']|[0].Value,Alhalozat:SubnetId,Cim:CidrBlock,Zona:AvailabilityZone,Nyilvanos:MapPublicIpOnLaunch}" --output table
aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC" "Name=tag:Projekt,Values=$PROJEKT" --query "RouteTables[].Routes[].{Hova:DestinationCidrBlock,Internet:GatewayId,NAT:NatGatewayId}" --output table
PROBAVEGE
cat > 02_ujra.sh <<'PROBAVEGE'
#!/bin/bash
# 02_halozat.sh - AWS: saját hálózat (VPC): alhálózatok, internetkijárat, útvonalak. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
PROJEKT='proba'                       # minden neve ezzel kezdődik: vizsga-vpc, vizsga-nyilvanos1…
HALO='10.0.0.0/16'                    # a teljes hálózat címtartománya
NYILVANOS1='10.0.1.0/24'              # nyilvános alhálózat: innen és ide van internet
NYILVANOS2='10.0.2.0/24'             # ha második nyilvános is kell, másik zónában (terheléselosztóhoz kötelező)
BELSO1='10.0.11.0/24'                # ha belső alhálózat is kell: kívülről nem érhető el
BELSO2='10.0.12.0/24'                # ha második belső is kell, másik zónában (RDS-hez kötelező)
#NAT='igen'                           # ha a belső gépek kiléphessenek az internetre (NAT gateway, óránként pénzbe kerül!)
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni; címkék: ezekről ismeri fel később, mi a miénk
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
cimke(){ echo "ResourceType=$1,Tags=[{Key=Name,Value=$PROJEKT-$2},{Key=Projekt,Value=$PROJEKT}]"; }
# [-] A hálózat (VPC); ha már van ilyen nevű, azt használja
VPC=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$PROJEKT-vpc" --query 'Vpcs[0].VpcId' --output text)
if [ "$VPC" = None ]; then
    VPC=$(aws ec2 create-vpc --cidr-block "$HALO" --tag-specifications "$(cimke vpc vpc)" --query Vpc.VpcId --output text)
    aws ec2 wait vpc-available --vpc-ids "$VPC"
fi
aws ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-hostnames
# [-] Internetkijárat (internet gateway)
IGW=$(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC" --query 'InternetGateways[0].InternetGatewayId' --output text)
if [ "$IGW" = None ]; then
    IGW=$(aws ec2 create-internet-gateway --tag-specifications "$(cimke internet-gateway igw)" --query InternetGateway.InternetGatewayId --output text)
    aws ec2 attach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$VPC"
fi
# [-] Útvonaltáblák: a nyilvános az internetkijáratra mutat
utvonal(){
    local R; R=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC" "Name=tag:Name,Values=$PROJEKT-$1" --query 'RouteTables[0].RouteTableId' --output text)
    [ "$R" = None ] && R=$(aws ec2 create-route-table --vpc-id "$VPC" --tag-specifications "$(cimke route-table "$1")" --query RouteTable.RouteTableId --output text)
    echo "$R"
}
UT_NY=$(utvonal ut-nyilvanos)
aws ec2 create-route --route-table-id "$UT_NY" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW" >/dev/null 2>&1
# [-] Alhálózatok: név, cím, hányadik zóna, útvonaltábla
ZONA=($(aws ec2 describe-availability-zones --filters Name=state,Values=available --query 'sort(AvailabilityZones[].ZoneName)' --output text))
alhalo(){
    local S; S=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "Name=tag:Name,Values=$PROJEKT-$1" --query 'Subnets[0].SubnetId' --output text)
    [ "$S" = None ] && S=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block "$2" --availability-zone "${ZONA[$3]}" --tag-specifications "$(cimke subnet "$1")" --query Subnet.SubnetId --output text)
    aws ec2 associate-route-table --route-table-id "$4" --subnet-id "$S" >/dev/null 2>&1
    echo "$S"
}
NY1=$(alhalo nyilvanos1 "$NYILVANOS1" 0 "$UT_NY")
aws ec2 modify-subnet-attribute --subnet-id "$NY1" --map-public-ip-on-launch
# [NYILVANOS2] Második nyilvános alhálózat, másik zónában
[ -n "$NYILVANOS2" ] && NY2=$(alhalo nyilvanos2 "$NYILVANOS2" 1 "$UT_NY") && aws ec2 modify-subnet-attribute --subnet-id "$NY2" --map-public-ip-on-launch
[ -n "$BELSO1$BELSO2" ] && UT_B=$(utvonal ut-belso)
# [BELSO1] Belső alhálózat
[ -n "$BELSO1" ] && alhalo belso1 "$BELSO1" 0 "$UT_B" >/dev/null
# [BELSO2] Második belső alhálózat, másik zónában
[ -n "$BELSO2" ] && alhalo belso2 "$BELSO2" 1 "$UT_B" >/dev/null
# [NAT] NAT gateway a nyilvános alhálózatban, a belső útvonaltábla erre mutat
if [ -n "$NAT" ]; then
    N=$(aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$VPC" Name=state,Values=available,pending --query 'NatGateways[0].NatGatewayId' --output text)
    if [ "$N" = None ]; then
        IP=$(aws ec2 allocate-address --domain vpc --tag-specifications "$(cimke elastic-ip nat-ip)" --query AllocationId --output text)
        N=$(aws ec2 create-nat-gateway --subnet-id "$NY1" --allocation-id "$IP" --tag-specifications "$(cimke natgateway nat)" --query NatGateway.NatGatewayId --output text)
    fi
    aws ec2 wait nat-gateway-available --nat-gateway-ids "$N"
    aws ec2 create-route --route-table-id "$(utvonal ut-belso)" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$N" >/dev/null 2>&1
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-vpcs --vpc-ids "$VPC" --query "Vpcs[].{Nev:Tags[?Key=='Name']|[0].Value,VPC:VpcId,Cim:CidrBlock,Allapot:State}" --output table
aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" --query "sort_by(Subnets,&CidrBlock)[].{Nev:Tags[?Key=='Name']|[0].Value,Alhalozat:SubnetId,Cim:CidrBlock,Zona:AvailabilityZone,Nyilvanos:MapPublicIpOnLaunch}" --output table
aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC" "Name=tag:Projekt,Values=$PROJEKT" --query "RouteTables[].Routes[].{Hova:DestinationCidrBlock,Internet:GatewayId,NAT:NatGatewayId}" --output table
PROBAVEGE
cat > 03_tuzfal.sh <<'PROBAVEGE'
#!/bin/bash
# 03_tuzfal.sh - AWS: tűzfal (security group): melyik port honnan érhető el. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba-sg'                        # a csoport neve; ha nincs, létrehozza
PORTOK='22 80 443'                    # bárhonnan elérhető portok (ha nincs ilyen: '')
PROJEKT='proba'                       # ha a 2. blokk saját hálózatába kell (nélküle az alap hálózatba)
CSAK_INNEN='3306|10.0.0.0/16'        # ha egy port csak egy hálózatból - port|honnan, szóközzel több is
CSOPORTBOL='5432|proba-sg'            # ha egy port csak egy másik csoport gépeiről - port|csoport
UDP='53'                             # ha UDP-port is kell - portok szóközzel
PING='igen'                          # ha a gép pingelhető legyen
LEZAR='22'                           # ha egy bárhonnan nyitott portot be kell zárni - port
#GEP='web1'                           # ha egy már futó gépre is rá kell tenni - a gép neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
SZURO='Name=isDefault,Values=true'
# [PROJEKT] A saját hálózat
[ -n "$PROJEKT" ] && SZURO="Name=tag:Name,Values=$PROJEKT-vpc"
VPC=$(aws ec2 describe-vpcs --filters "$SZURO" --query 'Vpcs[0].VpcId' --output text)
[ "$VPC" = None ] && { echo "NINCS ILYEN HÁLÓZAT ($SZURO)"; exit 1; }
# [-] A csoport létrehozása, ha még nincs
csoport(){ aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$1" --query 'SecurityGroups[0].GroupId' --output text; }
SG=$(csoport "$NEV")
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$NEV" --description "$NEV" --vpc-id "$VPC" --query GroupId --output text)
# [-] Szabály hozzáadása; ha már van ilyen, marad
nyit(){ aws ec2 authorize-security-group-ingress --group-id "$SG" "$@" >/dev/null 2>/tmp/sg.hiba || grep -q Duplicate /tmp/sg.hiba || cat /tmp/sg.hiba; }
for p in $PORTOK; do nyit --protocol tcp --port "$p" --cidr 0.0.0.0/0; done
# [CSAK_INNEN] Csak egy hálózatból
for x in $CSAK_INNEN; do nyit --protocol tcp --port "${x%%|*}" --cidr "${x#*|}"; done
# [CSOPORTBOL] Csak egy másik csoport gépeiről
for x in $CSOPORTBOL; do nyit --protocol tcp --port "${x%%|*}" --source-group "$(csoport "${x#*|}")"; done
# [UDP] UDP-portok
for p in $UDP; do nyit --protocol udp --port "$p" --cidr 0.0.0.0/0; done
# [PING] Ping
[ -n "$PING" ] && nyit --protocol icmp --port -1 --cidr 0.0.0.0/0
# [LEZAR] Port bezárása
for p in $LEZAR; do aws ec2 revoke-security-group-ingress --group-id "$SG" --protocol tcp --port "$p" --cidr 0.0.0.0/0 >/dev/null && echo "Bezárva: $p"; done
# [GEP] A csoport rátétele egy futó gépre (a meglévők mellé)
if [ -n "$GEP" ]; then
    I=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running,stopped --query 'Reservations[0].Instances[0].InstanceId' --output text)
    MEG=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].SecurityGroups[].GroupId' --output text)
    aws ec2 modify-instance-attribute --instance-id "$I" --groups $(printf '%s\n' $MEG "$SG" | sort -u)
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
echo "$NEV = $SG (hálózat: $VPC)"
aws ec2 describe-security-groups --group-ids "$SG" --query "SecurityGroups[0].IpPermissions[].{Protokoll:IpProtocol,Tol:FromPort,Ig:ToPort,Honnan:join(', ', [IpRanges[].CidrIp, UserIdGroupPairs[].GroupId][])}" --output table
PROBAVEGE
cat > 04_gep_amazon.sh <<'PROBAVEGE'
#!/bin/bash
# 04_gep.sh - AWS: virtuális gép (EC2): kulcs, tűzfal, gép, webszerver, fix cím. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba1 proba2'                   # a gép neve; több egyforma gép szóközzel: 'web1 web2'
RENDSZER='amazon'                     # amazon · ubuntu · windows
TIPUS='t3.micro'                      # a gép mérete (Windowshoz: t3.medium)
PORTOK='22 80'                        # bárhonnan elérhető portok (Windowshoz: 3389)
PROJEKT='proba'                       # ha a 2. blokk saját hálózatába kell (nélküle az alap hálózatba)
#ALHALOZAT='nyilvanos2'               # ha nem a nyilvanos1 alhálózatba - nyilvanos2 · belso1 · belso2 (a PROJEKT-tel együtt)
LEMEZ_GB='10'                         # ha nagyobb rendszerlemez kell - GB
WEB='<h1>Szia!</h1>'                 # ha webszerver is kell rá, ezzel a kezdőlappal
#INDULO_SZKRIPT='telepit.sh'          # ha az első induláskor a saját szkripted fusson le rajta - fájl
FIX_IP='igen'                        # ha a nyilvános cím leállítás után se változzon (Elastic IP)
SZEREPKOR='LabInstanceProfile'       # ha a gép más AWS-szolgáltatást is elér (S3), vagy SSH nélkül kell kezelni - IAM-szerepkör
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] Kulcs a belépéshez: ~/vizsga-kulcs.pem
if [ ! -s ~/vizsga-kulcs.pem ]; then
    aws ec2 delete-key-pair --key-name vizsga-kulcs >/dev/null 2>&1
    (umask 077; aws ec2 create-key-pair --key-name vizsga-kulcs --query KeyMaterial --output text > ~/vizsga-kulcs.pem)
fi
# [-] A rendszer legfrissebb képe (AMI) és a belépő felhasználó neve
case $RENDSZER in
    amazon)  U='/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64'; FH=ec2-user; KI=amazon; MINTA='al2023-ami-2023.*-x86_64';;
    ubuntu)  U='/aws/service/canonical/ubuntu/server/26.04/stable/current/amd64/hvm/ebs-gp3/ami-id /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id'; FH=ubuntu; KI=099720109477; MINTA='ubuntu/images/hvm-ssd-gp3/ubuntu-*-26.04-amd64-server-*';;
    windows) U='/aws/service/ami-windows-latest/Windows_Server-2025-English-Full-Base /aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base'; FH=Administrator; KI=amazon; MINTA='Windows_Server-2025-English-Full-Base-*';;
esac
for u in $U; do
    AMI=$(aws ssm get-parameters --names "$u" --query 'Parameters[0].Value' --output text 2>/dev/null)
    [ "${AMI:-None}" != None ] && break
done
[ "${AMI:-None}" = None ] && AMI=$(aws ec2 describe-images --owners "$KI" --filters "Name=name,Values=$MINTA" Name=state,Values=available --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
echo "Rendszerkép: $AMI"
# [-] Hálózat: az alap, vagy a saját
VSZ='Name=isDefault,Values=true'; ASZ='Name=default-for-az,Values=true'; NYILV=true
# [PROJEKT] A saját hálózat nyilvános alhálózata
[ -n "$PROJEKT" ] && VSZ="Name=tag:Name,Values=$PROJEKT-vpc" && ASZ="Name=tag:Name,Values=$PROJEKT-${ALHALOZAT:-nyilvanos1}"
# [ALHALOZAT] Belső alhálózatban nincs nyilvános cím
case $ALHALOZAT in belso*) NYILV=false;; esac
VPC=$(aws ec2 describe-vpcs --filters "$VSZ" --query 'Vpcs[0].VpcId' --output text)
ALH=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "$ASZ" --query 'sort_by(Subnets,&AvailabilityZone)[0].SubnetId' --output text)
[ "$ALH" = None ] && { echo "NINCS ILYEN HÁLÓZAT VAGY ALHÁLÓZAT ($VSZ, $ASZ)"; exit 1; }
# [-] Tűzfal (security group) a megadott portokkal
SGN="${NEV%% *}-sg"
SG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$SGN" --query 'SecurityGroups[0].GroupId' --output text)
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$SGN" --description "$SGN" --vpc-id "$VPC" --query GroupId --output text)
for p in $PORTOK; do aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port "$p" --cidr 0.0.0.0/0 >/dev/null 2>&1; done
OPC=()
# [LEMEZ_GB] Nagyobb rendszerlemez
if [ -n "$LEMEZ_GB" ]; then
    RD=$(aws ec2 describe-images --image-ids "$AMI" --query 'Images[0].RootDeviceName' --output text)
    OPC+=(--block-device-mappings "DeviceName=$RD,Ebs={VolumeSize=$LEMEZ_GB,VolumeType=gp3,DeleteOnTermination=true}")
fi
# [WEB] Webszerver: ez a szkript a gép első indulásakor fut le (user data)
if [ -n "$WEB" ] && [ "$RENDSZER" = windows ]; then
    printf '<powershell>\nInstall-WindowsFeature Web-Server\nSet-Content C:\\inetpub\\wwwroot\\index.html "%s" -Encoding UTF8\n</powershell>\n' "$WEB" > indulo.txt
elif [ -n "$WEB" ]; then
    cat > indulo.txt <<VEGE2
#!/bin/bash
if command -v dnf; then dnf -y install httpd; systemctl enable --now httpd
else export DEBIAN_FRONTEND=noninteractive; apt-get update; apt-get -y install apache2; fi
echo '<meta charset="utf-8">$WEB<p>'"\$(hostname)</p>" > /var/www/html/index.html
VEGE2
fi
# [INDULO_SZKRIPT] A saját szkript a webszerver után
if [ -n "$INDULO_SZKRIPT" ]; then
    [ -n "$WEB" ] && sed 1d "$INDULO_SZKRIPT" >> indulo.txt || cp "$INDULO_SZKRIPT" indulo.txt
fi
[ -n "$WEB$INDULO_SZKRIPT" ] && OPC+=(--user-data file://indulo.txt)
# [SZEREPKOR] IAM-szerepkör a gépnek
[ -n "$SZEREPKOR" ] && OPC+=(--iam-instance-profile "Name=$SZEREPKOR")
# [-] A gépek létrehozása; ami már van, azt elindítja
GEPEK=''
for n in $NEV; do
    I=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$n" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[0].Instances[0].InstanceId' --output text)
    if [ "$I" != None ]; then
        echo "Már van $n ($I), elindítom"
        [ "$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].State.Name' --output text)" = stopping ] && aws ec2 wait instance-stopped --instance-ids "$I"
        aws ec2 start-instances --instance-ids "$I" >/dev/null
    else
        I=$(aws ec2 run-instances --image-id "$AMI" --instance-type "$TIPUS" --key-name vizsga-kulcs "${OPC[@]}" \
            --network-interfaces "DeviceIndex=0,SubnetId=$ALH,Groups=$SG,AssociatePublicIpAddress=$NYILV" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$n},{Key=Belepes,Value=$FH}]" --query 'Instances[0].InstanceId' --output text)
    fi
    [ -z "$I" ] && { echo "NEM JÖTT LÉTRE: $n (a hiba fent)"; continue; }
    aws ec2 wait instance-running --instance-ids "$I"; GEPEK="$GEPEK $I"
    # [FIX_IP] Fix nyilvános cím
    if [ -n "$FIX_IP" ]; then
        A=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
        [ "$A" = None ] && A=$(aws ec2 allocate-address --domain vpc --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=$n-ip}]" --query AllocationId --output text)
        aws ec2 associate-address --instance-id "$I" --allocation-id "$A" >/dev/null
    fi
done
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
[ -z "$GEPEK" ] && exit 1
aws ec2 describe-instances --instance-ids $GEPEK --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Tipus:InstanceType,Allapot:State.Name,Kulso:PublicIpAddress,Belso:PrivateIpAddress}" --output table
for i in $GEPEK; do
    IP=$(aws ec2 describe-instances --instance-ids "$i" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
    [ "$IP" = None ] && { echo "$i: nincs nyilvános címe, csak a hálózaton belülről érhető el"; continue; }
    if [ "$RENDSZER" = windows ]; then
        echo "A jelszóra várok (kb. 5 perc)…"; aws ec2 wait password-data-available --instance-id "$i"
        echo "Távoli asztal: $IP  Administrator  $(aws ec2 get-password-data --instance-id "$i" --priv-launch-key ~/vizsga-kulcs.pem --query PasswordData --output text)"
    elif [[ " $PORTOK " == *' 22 '* ]]; then
        for k in $(seq 24); do ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 "$FH@$IP" 'hostname; . /etc/os-release; echo "$PRETTY_NAME"; free -h | head -2; df -h /' && break; sleep 5; done
        echo "Belépés: ssh -i ~/vizsga-kulcs.pem $FH@$IP"
    fi
    # [WEB] A weboldal: telepítés után 1-2 percig is tarthat
    if [ -n "$WEB" ]; then
        for k in $(seq 40); do curl -sf -m 5 "http://$IP" && break; sleep 5; done
        echo "Böngészőben: http://$IP"
    fi
done
PROBAVEGE
cat > 04_gep_ubuntu.sh <<'PROBAVEGE'
#!/bin/bash
# 04_gep.sh - AWS: virtuális gép (EC2): kulcs, tűzfal, gép, webszerver, fix cím. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba3'                          # a gép neve; több egyforma gép szóközzel: 'web1 web2'
RENDSZER='ubuntu'                     # amazon · ubuntu · windows
TIPUS='t3.micro'                      # a gép mérete (Windowshoz: t3.medium)
PORTOK='22 80'                        # bárhonnan elérhető portok (Windowshoz: 3389)
#PROJEKT='vizsga'                     # ha a 2. blokk saját hálózatába kell (nélküle az alap hálózatba)
#ALHALOZAT='nyilvanos2'               # ha nem a nyilvanos1 alhálózatba - nyilvanos2 · belso1 · belso2 (a PROJEKT-tel együtt)
#LEMEZ_GB='20'                        # ha nagyobb rendszerlemez kell - GB
#WEB='<h1>Szia!</h1>'                 # ha webszerver is kell rá, ezzel a kezdőlappal
INDULO_SZKRIPT='telepit.sh'           # ha az első induláskor a saját szkripted fusson le rajta - fájl
#FIX_IP='igen'                        # ha a nyilvános cím leállítás után se változzon (Elastic IP)
#SZEREPKOR='LabInstanceProfile'       # ha a gép más AWS-szolgáltatást is elér (S3), vagy SSH nélkül kell kezelni - IAM-szerepkör
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] Kulcs a belépéshez: ~/vizsga-kulcs.pem
if [ ! -s ~/vizsga-kulcs.pem ]; then
    aws ec2 delete-key-pair --key-name vizsga-kulcs >/dev/null 2>&1
    (umask 077; aws ec2 create-key-pair --key-name vizsga-kulcs --query KeyMaterial --output text > ~/vizsga-kulcs.pem)
fi
# [-] A rendszer legfrissebb képe (AMI) és a belépő felhasználó neve
case $RENDSZER in
    amazon)  U='/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64'; FH=ec2-user; KI=amazon; MINTA='al2023-ami-2023.*-x86_64';;
    ubuntu)  U='/aws/service/canonical/ubuntu/server/26.04/stable/current/amd64/hvm/ebs-gp3/ami-id /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id'; FH=ubuntu; KI=099720109477; MINTA='ubuntu/images/hvm-ssd-gp3/ubuntu-*-26.04-amd64-server-*';;
    windows) U='/aws/service/ami-windows-latest/Windows_Server-2025-English-Full-Base /aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base'; FH=Administrator; KI=amazon; MINTA='Windows_Server-2025-English-Full-Base-*';;
esac
for u in $U; do
    AMI=$(aws ssm get-parameters --names "$u" --query 'Parameters[0].Value' --output text 2>/dev/null)
    [ "${AMI:-None}" != None ] && break
done
[ "${AMI:-None}" = None ] && AMI=$(aws ec2 describe-images --owners "$KI" --filters "Name=name,Values=$MINTA" Name=state,Values=available --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
echo "Rendszerkép: $AMI"
# [-] Hálózat: az alap, vagy a saját
VSZ='Name=isDefault,Values=true'; ASZ='Name=default-for-az,Values=true'; NYILV=true
# [PROJEKT] A saját hálózat nyilvános alhálózata
[ -n "$PROJEKT" ] && VSZ="Name=tag:Name,Values=$PROJEKT-vpc" && ASZ="Name=tag:Name,Values=$PROJEKT-${ALHALOZAT:-nyilvanos1}"
# [ALHALOZAT] Belső alhálózatban nincs nyilvános cím
case $ALHALOZAT in belso*) NYILV=false;; esac
VPC=$(aws ec2 describe-vpcs --filters "$VSZ" --query 'Vpcs[0].VpcId' --output text)
ALH=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "$ASZ" --query 'sort_by(Subnets,&AvailabilityZone)[0].SubnetId' --output text)
[ "$ALH" = None ] && { echo "NINCS ILYEN HÁLÓZAT VAGY ALHÁLÓZAT ($VSZ, $ASZ)"; exit 1; }
# [-] Tűzfal (security group) a megadott portokkal
SGN="${NEV%% *}-sg"
SG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$SGN" --query 'SecurityGroups[0].GroupId' --output text)
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$SGN" --description "$SGN" --vpc-id "$VPC" --query GroupId --output text)
for p in $PORTOK; do aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port "$p" --cidr 0.0.0.0/0 >/dev/null 2>&1; done
OPC=()
# [LEMEZ_GB] Nagyobb rendszerlemez
if [ -n "$LEMEZ_GB" ]; then
    RD=$(aws ec2 describe-images --image-ids "$AMI" --query 'Images[0].RootDeviceName' --output text)
    OPC+=(--block-device-mappings "DeviceName=$RD,Ebs={VolumeSize=$LEMEZ_GB,VolumeType=gp3,DeleteOnTermination=true}")
fi
# [WEB] Webszerver: ez a szkript a gép első indulásakor fut le (user data)
if [ -n "$WEB" ] && [ "$RENDSZER" = windows ]; then
    printf '<powershell>\nInstall-WindowsFeature Web-Server\nSet-Content C:\\inetpub\\wwwroot\\index.html "%s" -Encoding UTF8\n</powershell>\n' "$WEB" > indulo.txt
elif [ -n "$WEB" ]; then
    cat > indulo.txt <<VEGE2
#!/bin/bash
if command -v dnf; then dnf -y install httpd; systemctl enable --now httpd
else export DEBIAN_FRONTEND=noninteractive; apt-get update; apt-get -y install apache2; fi
echo '<meta charset="utf-8">$WEB<p>'"\$(hostname)</p>" > /var/www/html/index.html
VEGE2
fi
# [INDULO_SZKRIPT] A saját szkript a webszerver után
if [ -n "$INDULO_SZKRIPT" ]; then
    [ -n "$WEB" ] && sed 1d "$INDULO_SZKRIPT" >> indulo.txt || cp "$INDULO_SZKRIPT" indulo.txt
fi
[ -n "$WEB$INDULO_SZKRIPT" ] && OPC+=(--user-data file://indulo.txt)
# [SZEREPKOR] IAM-szerepkör a gépnek
[ -n "$SZEREPKOR" ] && OPC+=(--iam-instance-profile "Name=$SZEREPKOR")
# [-] A gépek létrehozása; ami már van, azt elindítja
GEPEK=''
for n in $NEV; do
    I=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$n" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[0].Instances[0].InstanceId' --output text)
    if [ "$I" != None ]; then
        echo "Már van $n ($I), elindítom"
        [ "$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].State.Name' --output text)" = stopping ] && aws ec2 wait instance-stopped --instance-ids "$I"
        aws ec2 start-instances --instance-ids "$I" >/dev/null
    else
        I=$(aws ec2 run-instances --image-id "$AMI" --instance-type "$TIPUS" --key-name vizsga-kulcs "${OPC[@]}" \
            --network-interfaces "DeviceIndex=0,SubnetId=$ALH,Groups=$SG,AssociatePublicIpAddress=$NYILV" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$n},{Key=Belepes,Value=$FH}]" --query 'Instances[0].InstanceId' --output text)
    fi
    [ -z "$I" ] && { echo "NEM JÖTT LÉTRE: $n (a hiba fent)"; continue; }
    aws ec2 wait instance-running --instance-ids "$I"; GEPEK="$GEPEK $I"
    # [FIX_IP] Fix nyilvános cím
    if [ -n "$FIX_IP" ]; then
        A=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
        [ "$A" = None ] && A=$(aws ec2 allocate-address --domain vpc --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=$n-ip}]" --query AllocationId --output text)
        aws ec2 associate-address --instance-id "$I" --allocation-id "$A" >/dev/null
    fi
done
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
[ -z "$GEPEK" ] && exit 1
aws ec2 describe-instances --instance-ids $GEPEK --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Tipus:InstanceType,Allapot:State.Name,Kulso:PublicIpAddress,Belso:PrivateIpAddress}" --output table
for i in $GEPEK; do
    IP=$(aws ec2 describe-instances --instance-ids "$i" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
    [ "$IP" = None ] && { echo "$i: nincs nyilvános címe, csak a hálózaton belülről érhető el"; continue; }
    if [ "$RENDSZER" = windows ]; then
        echo "A jelszóra várok (kb. 5 perc)…"; aws ec2 wait password-data-available --instance-id "$i"
        echo "Távoli asztal: $IP  Administrator  $(aws ec2 get-password-data --instance-id "$i" --priv-launch-key ~/vizsga-kulcs.pem --query PasswordData --output text)"
    elif [[ " $PORTOK " == *' 22 '* ]]; then
        for k in $(seq 24); do ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 "$FH@$IP" 'hostname; . /etc/os-release; echo "$PRETTY_NAME"; free -h | head -2; df -h /' && break; sleep 5; done
        echo "Belépés: ssh -i ~/vizsga-kulcs.pem $FH@$IP"
    fi
    # [WEB] A weboldal: telepítés után 1-2 percig is tarthat
    if [ -n "$WEB" ]; then
        for k in $(seq 40); do curl -sf -m 5 "http://$IP" && break; sleep 5; done
        echo "Böngészőben: http://$IP"
    fi
done
PROBAVEGE
cat > 04_ujra.sh <<'PROBAVEGE'
#!/bin/bash
# 04_gep.sh - AWS: virtuális gép (EC2): kulcs, tűzfal, gép, webszerver, fix cím. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba1 proba2'                   # a gép neve; több egyforma gép szóközzel: 'web1 web2'
RENDSZER='amazon'                     # amazon · ubuntu · windows
TIPUS='t3.micro'                      # a gép mérete (Windowshoz: t3.medium)
PORTOK='22 80'                        # bárhonnan elérhető portok (Windowshoz: 3389)
PROJEKT='proba'                       # ha a 2. blokk saját hálózatába kell (nélküle az alap hálózatba)
#ALHALOZAT='nyilvanos2'               # ha nem a nyilvanos1 alhálózatba - nyilvanos2 · belso1 · belso2 (a PROJEKT-tel együtt)
#LEMEZ_GB='20'                        # ha nagyobb rendszerlemez kell - GB
WEB='<h1>Szia!</h1>'                 # ha webszerver is kell rá, ezzel a kezdőlappal
#INDULO_SZKRIPT='telepit.sh'          # ha az első induláskor a saját szkripted fusson le rajta - fájl
FIX_IP='igen'                        # ha a nyilvános cím leállítás után se változzon (Elastic IP)
#SZEREPKOR='LabInstanceProfile'       # ha a gép más AWS-szolgáltatást is elér (S3), vagy SSH nélkül kell kezelni - IAM-szerepkör
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] Kulcs a belépéshez: ~/vizsga-kulcs.pem
if [ ! -s ~/vizsga-kulcs.pem ]; then
    aws ec2 delete-key-pair --key-name vizsga-kulcs >/dev/null 2>&1
    (umask 077; aws ec2 create-key-pair --key-name vizsga-kulcs --query KeyMaterial --output text > ~/vizsga-kulcs.pem)
fi
# [-] A rendszer legfrissebb képe (AMI) és a belépő felhasználó neve
case $RENDSZER in
    amazon)  U='/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64'; FH=ec2-user; KI=amazon; MINTA='al2023-ami-2023.*-x86_64';;
    ubuntu)  U='/aws/service/canonical/ubuntu/server/26.04/stable/current/amd64/hvm/ebs-gp3/ami-id /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id'; FH=ubuntu; KI=099720109477; MINTA='ubuntu/images/hvm-ssd-gp3/ubuntu-*-26.04-amd64-server-*';;
    windows) U='/aws/service/ami-windows-latest/Windows_Server-2025-English-Full-Base /aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base'; FH=Administrator; KI=amazon; MINTA='Windows_Server-2025-English-Full-Base-*';;
esac
for u in $U; do
    AMI=$(aws ssm get-parameters --names "$u" --query 'Parameters[0].Value' --output text 2>/dev/null)
    [ "${AMI:-None}" != None ] && break
done
[ "${AMI:-None}" = None ] && AMI=$(aws ec2 describe-images --owners "$KI" --filters "Name=name,Values=$MINTA" Name=state,Values=available --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
echo "Rendszerkép: $AMI"
# [-] Hálózat: az alap, vagy a saját
VSZ='Name=isDefault,Values=true'; ASZ='Name=default-for-az,Values=true'; NYILV=true
# [PROJEKT] A saját hálózat nyilvános alhálózata
[ -n "$PROJEKT" ] && VSZ="Name=tag:Name,Values=$PROJEKT-vpc" && ASZ="Name=tag:Name,Values=$PROJEKT-${ALHALOZAT:-nyilvanos1}"
# [ALHALOZAT] Belső alhálózatban nincs nyilvános cím
case $ALHALOZAT in belso*) NYILV=false;; esac
VPC=$(aws ec2 describe-vpcs --filters "$VSZ" --query 'Vpcs[0].VpcId' --output text)
ALH=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "$ASZ" --query 'sort_by(Subnets,&AvailabilityZone)[0].SubnetId' --output text)
[ "$ALH" = None ] && { echo "NINCS ILYEN HÁLÓZAT VAGY ALHÁLÓZAT ($VSZ, $ASZ)"; exit 1; }
# [-] Tűzfal (security group) a megadott portokkal
SGN="${NEV%% *}-sg"
SG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$SGN" --query 'SecurityGroups[0].GroupId' --output text)
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$SGN" --description "$SGN" --vpc-id "$VPC" --query GroupId --output text)
for p in $PORTOK; do aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port "$p" --cidr 0.0.0.0/0 >/dev/null 2>&1; done
OPC=()
# [LEMEZ_GB] Nagyobb rendszerlemez
if [ -n "$LEMEZ_GB" ]; then
    RD=$(aws ec2 describe-images --image-ids "$AMI" --query 'Images[0].RootDeviceName' --output text)
    OPC+=(--block-device-mappings "DeviceName=$RD,Ebs={VolumeSize=$LEMEZ_GB,VolumeType=gp3,DeleteOnTermination=true}")
fi
# [WEB] Webszerver: ez a szkript a gép első indulásakor fut le (user data)
if [ -n "$WEB" ] && [ "$RENDSZER" = windows ]; then
    printf '<powershell>\nInstall-WindowsFeature Web-Server\nSet-Content C:\\inetpub\\wwwroot\\index.html "%s" -Encoding UTF8\n</powershell>\n' "$WEB" > indulo.txt
elif [ -n "$WEB" ]; then
    cat > indulo.txt <<VEGE2
#!/bin/bash
if command -v dnf; then dnf -y install httpd; systemctl enable --now httpd
else export DEBIAN_FRONTEND=noninteractive; apt-get update; apt-get -y install apache2; fi
echo '<meta charset="utf-8">$WEB<p>'"\$(hostname)</p>" > /var/www/html/index.html
VEGE2
fi
# [INDULO_SZKRIPT] A saját szkript a webszerver után
if [ -n "$INDULO_SZKRIPT" ]; then
    [ -n "$WEB" ] && sed 1d "$INDULO_SZKRIPT" >> indulo.txt || cp "$INDULO_SZKRIPT" indulo.txt
fi
[ -n "$WEB$INDULO_SZKRIPT" ] && OPC+=(--user-data file://indulo.txt)
# [SZEREPKOR] IAM-szerepkör a gépnek
[ -n "$SZEREPKOR" ] && OPC+=(--iam-instance-profile "Name=$SZEREPKOR")
# [-] A gépek létrehozása; ami már van, azt elindítja
GEPEK=''
for n in $NEV; do
    I=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$n" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[0].Instances[0].InstanceId' --output text)
    if [ "$I" != None ]; then
        echo "Már van $n ($I), elindítom"
        [ "$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].State.Name' --output text)" = stopping ] && aws ec2 wait instance-stopped --instance-ids "$I"
        aws ec2 start-instances --instance-ids "$I" >/dev/null
    else
        I=$(aws ec2 run-instances --image-id "$AMI" --instance-type "$TIPUS" --key-name vizsga-kulcs "${OPC[@]}" \
            --network-interfaces "DeviceIndex=0,SubnetId=$ALH,Groups=$SG,AssociatePublicIpAddress=$NYILV" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$n},{Key=Belepes,Value=$FH}]" --query 'Instances[0].InstanceId' --output text)
    fi
    [ -z "$I" ] && { echo "NEM JÖTT LÉTRE: $n (a hiba fent)"; continue; }
    aws ec2 wait instance-running --instance-ids "$I"; GEPEK="$GEPEK $I"
    # [FIX_IP] Fix nyilvános cím
    if [ -n "$FIX_IP" ]; then
        A=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
        [ "$A" = None ] && A=$(aws ec2 allocate-address --domain vpc --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=$n-ip}]" --query AllocationId --output text)
        aws ec2 associate-address --instance-id "$I" --allocation-id "$A" >/dev/null
    fi
done
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
[ -z "$GEPEK" ] && exit 1
aws ec2 describe-instances --instance-ids $GEPEK --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Tipus:InstanceType,Allapot:State.Name,Kulso:PublicIpAddress,Belso:PrivateIpAddress}" --output table
for i in $GEPEK; do
    IP=$(aws ec2 describe-instances --instance-ids "$i" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
    [ "$IP" = None ] && { echo "$i: nincs nyilvános címe, csak a hálózaton belülről érhető el"; continue; }
    if [ "$RENDSZER" = windows ]; then
        echo "A jelszóra várok (kb. 5 perc)…"; aws ec2 wait password-data-available --instance-id "$i"
        echo "Távoli asztal: $IP  Administrator  $(aws ec2 get-password-data --instance-id "$i" --priv-launch-key ~/vizsga-kulcs.pem --query PasswordData --output text)"
    elif [[ " $PORTOK " == *' 22 '* ]]; then
        for k in $(seq 24); do ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 "$FH@$IP" 'hostname; . /etc/os-release; echo "$PRETTY_NAME"; free -h | head -2; df -h /' && break; sleep 5; done
        echo "Belépés: ssh -i ~/vizsga-kulcs.pem $FH@$IP"
    fi
    # [WEB] A weboldal: telepítés után 1-2 percig is tarthat
    if [ -n "$WEB" ]; then
        for k in $(seq 40); do curl -sf -m 5 "http://$IP" && break; sleep 5; done
        echo "Böngészőben: http://$IP"
    fi
done
PROBAVEGE
cat > 03_gepre.sh <<'PROBAVEGE'
#!/bin/bash
# 03_tuzfal.sh - AWS: tűzfal (security group): melyik port honnan érhető el. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba-sg'                        # a csoport neve; ha nincs, létrehozza
PORTOK='22 80 443'                    # bárhonnan elérhető portok (ha nincs ilyen: '')
PROJEKT='proba'                       # ha a 2. blokk saját hálózatába kell (nélküle az alap hálózatba)
#CSAK_INNEN='3306|10.0.0.0/16'        # ha egy port csak egy hálózatból - port|honnan, szóközzel több is
#CSOPORTBOL='5432|web-sg'             # ha egy port csak egy másik csoport gépeiről - port|csoport
#UDP='53'                             # ha UDP-port is kell - portok szóközzel
#PING='igen'                          # ha a gép pingelhető legyen
#LEZAR='22'                           # ha egy bárhonnan nyitott portot be kell zárni - port
GEP='proba1'                          # ha egy már futó gépre is rá kell tenni - a gép neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
SZURO='Name=isDefault,Values=true'
# [PROJEKT] A saját hálózat
[ -n "$PROJEKT" ] && SZURO="Name=tag:Name,Values=$PROJEKT-vpc"
VPC=$(aws ec2 describe-vpcs --filters "$SZURO" --query 'Vpcs[0].VpcId' --output text)
[ "$VPC" = None ] && { echo "NINCS ILYEN HÁLÓZAT ($SZURO)"; exit 1; }
# [-] A csoport létrehozása, ha még nincs
csoport(){ aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$1" --query 'SecurityGroups[0].GroupId' --output text; }
SG=$(csoport "$NEV")
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$NEV" --description "$NEV" --vpc-id "$VPC" --query GroupId --output text)
# [-] Szabály hozzáadása; ha már van ilyen, marad
nyit(){ aws ec2 authorize-security-group-ingress --group-id "$SG" "$@" >/dev/null 2>/tmp/sg.hiba || grep -q Duplicate /tmp/sg.hiba || cat /tmp/sg.hiba; }
for p in $PORTOK; do nyit --protocol tcp --port "$p" --cidr 0.0.0.0/0; done
# [CSAK_INNEN] Csak egy hálózatból
for x in $CSAK_INNEN; do nyit --protocol tcp --port "${x%%|*}" --cidr "${x#*|}"; done
# [CSOPORTBOL] Csak egy másik csoport gépeiről
for x in $CSOPORTBOL; do nyit --protocol tcp --port "${x%%|*}" --source-group "$(csoport "${x#*|}")"; done
# [UDP] UDP-portok
for p in $UDP; do nyit --protocol udp --port "$p" --cidr 0.0.0.0/0; done
# [PING] Ping
[ -n "$PING" ] && nyit --protocol icmp --port -1 --cidr 0.0.0.0/0
# [LEZAR] Port bezárása
for p in $LEZAR; do aws ec2 revoke-security-group-ingress --group-id "$SG" --protocol tcp --port "$p" --cidr 0.0.0.0/0 >/dev/null && echo "Bezárva: $p"; done
# [GEP] A csoport rátétele egy futó gépre (a meglévők mellé)
if [ -n "$GEP" ]; then
    I=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running,stopped --query 'Reservations[0].Instances[0].InstanceId' --output text)
    MEG=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].SecurityGroups[].GroupId' --output text)
    aws ec2 modify-instance-attribute --instance-id "$I" --groups $(printf '%s\n' $MEG "$SG" | sort -u)
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
echo "$NEV = $SG (hálózat: $VPC)"
aws ec2 describe-security-groups --group-ids "$SG" --query "SecurityGroups[0].IpPermissions[].{Protokoll:IpProtocol,Tol:FromPort,Ig:ToPort,Honnan:join(', ', [IpRanges[].CidrIp, UserIdGroupPairs[].GroupId][])}" --output table
PROBAVEGE
cat > 05_lemez.sh <<'PROBAVEGE'
#!/bin/bash
# 05_lemez.sh - AWS: lemez (EBS) egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='proba1'                          # melyik géphez - a gép neve
LEMEZ='proba-adat'                    # a lemez neve; ha még nincs, létrehozza
MERET_GB='5'                          # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
#KEPBOL='adat'                        # ha az új lemez egy másik lemez legutóbbi pillanatképéből készüljön - annak a lemeznek a neve
MAPPA='/adat'                        # ha a gépen belül is használatba kell venni: formázás, csatolás - mappa
PILLANATKEP='igen'                   # ha pillanatkép (snapshot) is kell róla
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] A gép és a zónája (a lemeznek ugyanabban a zónában kell lennie)
read -r I ZONA IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,Placement.AvailabilityZone,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
[ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $GEP"; exit 1; }
# [-] A lemez: ha már van, azt használja
V=$(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$LEMEZ" "Name=availability-zone,Values=$ZONA" --query 'Volumes[0].VolumeId' --output text)
if [ "$V" = None ]; then
    OPC=(--size "$MERET_GB")
    # [KEPBOL] A legutóbbi pillanatképből
    if [ -n "$KEPBOL" ]; then
        S=$(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$KEPBOL" Name=status,Values=completed --query 'sort_by(Snapshots,&StartTime)[-1].SnapshotId' --output text)
        [ "$S" = None ] && { echo "NINCS PILLANATKÉP: $KEPBOL"; exit 1; }
        OPC+=(--snapshot-id "$S"); echo "Pillanatképből: $S"
    fi
    V=$(aws ec2 create-volume "${OPC[@]}" --availability-zone "$ZONA" --volume-type gp3 --tag-specifications "ResourceType=volume,Tags=[{Key=Name,Value=$LEMEZ}]" --query VolumeId --output text)
    aws ec2 wait volume-available --volume-ids "$V"
fi
# [-] Növelés, ha a kért méret nagyobb
MOST=$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].Size' --output text)
if [ "$MERET_GB" -gt "$MOST" ]; then
    aws ec2 modify-volume --volume-id "$V" --size "$MERET_GB" >/dev/null && echo "Növelés: $MOST GB -> $MERET_GB GB"
    for k in $(seq 60); do
        a=$(aws ec2 describe-volumes-modifications --volume-ids "$V" --query 'VolumesModifications[0].ModificationState' --output text)
        case $a in optimizing|completed) break;; esac; sleep 5
    done
fi
# [-] Csatolás az első szabad eszköznévre
if [ "$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].State' --output text)" = available ]; then
    FOGLALT=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].BlockDeviceMappings[].DeviceName' --output text)
    for b in f g h i j k l m n o p; do [[ $FOGLALT == */dev/sd$b* ]] || break; done
    aws ec2 attach-volume --volume-id "$V" --instance-id "$I" --device "/dev/sd$b" >/dev/null
    aws ec2 wait volume-in-use --volume-ids "$V"
fi
# [MAPPA] A gépen belül: formázás (csak ha üres), csatolás, fstab, a fájlrendszer megnövelése
if [ -n "$MAPPA" ]; then
    ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${FH/None/ec2-user}@$IP" 'sudo bash -s' <<VEGE2
D=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${V/-/}
for i in \$(seq 30); do [ -e \$D ] && break; sleep 2; done
blkid \$D >/dev/null || mkfs.ext4 -q -L "$LEMEZ" \$D
# pillanatképből készült lemez: ugyanaz az azonosítója (UUID), mint az eredetinek - ha az is ezen a gépen van, kap egy újat
U=\$(blkid -c /dev/null -s UUID -o value \$D)
if [ \$(blkid -c /dev/null -t UUID="\$U" -o device | wc -l) -gt 1 ] && ! findmnt -n "\$(readlink -f \$D)" >/dev/null; then
    e2fsck -fy \$D >/dev/null 2>&1; tune2fs -U random -L "$LEMEZ" \$D >/dev/null
    U=\$(blkid -c /dev/null -s UUID -o value \$D)
fi
mkdir -p "$MAPPA"
grep -q "\$U" /etc/fstab || echo "UUID=\$U $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload; mount -a; resize2fs \$D 2>/dev/null
df -h "$MAPPA"; ls -la "$MAPPA"
VEGE2
fi
# [PILLANATKEP] Pillanatkép dátummal
if [ -n "$PILLANATKEP" ]; then
    S=$(aws ec2 create-snapshot --volume-id "$V" --description "$LEMEZ $(date +%Y-%m-%d_%H%M)" --tag-specifications "ResourceType=snapshot,Tags=[{Key=Name,Value=$LEMEZ-$(date +%Y%m%d-%H%M)},{Key=Lemez,Value=$LEMEZ}]" --query SnapshotId --output text)
    echo "Pillanatkép: $S (várok, míg elkészül)"; aws ec2 wait snapshot-completed --snapshot-ids "$S"
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$I" --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State,Eszkoz:Attachments[0].Device}" --output table
aws ec2 describe-snapshots --owner-ids self --query "sort_by(Snapshots,&StartTime)[].{Azonosito:SnapshotId,Lemez:Tags[?Key=='Lemez']|[0].Value,GB:VolumeSize,Mikor:StartTime,Allapot:State}" --output table
PROBAVEGE
cat > 05_noveles.sh <<'PROBAVEGE'
#!/bin/bash
# 05_lemez.sh - AWS: lemez (EBS) egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='proba1'                          # melyik géphez - a gép neve
LEMEZ='proba-adat'                    # a lemez neve; ha még nincs, létrehozza
MERET_GB='8'                          # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
#KEPBOL='adat'                        # ha az új lemez egy másik lemez legutóbbi pillanatképéből készüljön - annak a lemeznek a neve
MAPPA='/adat'                        # ha a gépen belül is használatba kell venni: formázás, csatolás - mappa
#PILLANATKEP='igen'                   # ha pillanatkép (snapshot) is kell róla
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] A gép és a zónája (a lemeznek ugyanabban a zónában kell lennie)
read -r I ZONA IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,Placement.AvailabilityZone,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
[ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $GEP"; exit 1; }
# [-] A lemez: ha már van, azt használja
V=$(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$LEMEZ" "Name=availability-zone,Values=$ZONA" --query 'Volumes[0].VolumeId' --output text)
if [ "$V" = None ]; then
    OPC=(--size "$MERET_GB")
    # [KEPBOL] A legutóbbi pillanatképből
    if [ -n "$KEPBOL" ]; then
        S=$(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$KEPBOL" Name=status,Values=completed --query 'sort_by(Snapshots,&StartTime)[-1].SnapshotId' --output text)
        [ "$S" = None ] && { echo "NINCS PILLANATKÉP: $KEPBOL"; exit 1; }
        OPC+=(--snapshot-id "$S"); echo "Pillanatképből: $S"
    fi
    V=$(aws ec2 create-volume "${OPC[@]}" --availability-zone "$ZONA" --volume-type gp3 --tag-specifications "ResourceType=volume,Tags=[{Key=Name,Value=$LEMEZ}]" --query VolumeId --output text)
    aws ec2 wait volume-available --volume-ids "$V"
fi
# [-] Növelés, ha a kért méret nagyobb
MOST=$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].Size' --output text)
if [ "$MERET_GB" -gt "$MOST" ]; then
    aws ec2 modify-volume --volume-id "$V" --size "$MERET_GB" >/dev/null && echo "Növelés: $MOST GB -> $MERET_GB GB"
    for k in $(seq 60); do
        a=$(aws ec2 describe-volumes-modifications --volume-ids "$V" --query 'VolumesModifications[0].ModificationState' --output text)
        case $a in optimizing|completed) break;; esac; sleep 5
    done
fi
# [-] Csatolás az első szabad eszköznévre
if [ "$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].State' --output text)" = available ]; then
    FOGLALT=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].BlockDeviceMappings[].DeviceName' --output text)
    for b in f g h i j k l m n o p; do [[ $FOGLALT == */dev/sd$b* ]] || break; done
    aws ec2 attach-volume --volume-id "$V" --instance-id "$I" --device "/dev/sd$b" >/dev/null
    aws ec2 wait volume-in-use --volume-ids "$V"
fi
# [MAPPA] A gépen belül: formázás (csak ha üres), csatolás, fstab, a fájlrendszer megnövelése
if [ -n "$MAPPA" ]; then
    ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${FH/None/ec2-user}@$IP" 'sudo bash -s' <<VEGE2
D=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${V/-/}
for i in \$(seq 30); do [ -e \$D ] && break; sleep 2; done
blkid \$D >/dev/null || mkfs.ext4 -q -L "$LEMEZ" \$D
# pillanatképből készült lemez: ugyanaz az azonosítója (UUID), mint az eredetinek - ha az is ezen a gépen van, kap egy újat
U=\$(blkid -c /dev/null -s UUID -o value \$D)
if [ \$(blkid -c /dev/null -t UUID="\$U" -o device | wc -l) -gt 1 ] && ! findmnt -n "\$(readlink -f \$D)" >/dev/null; then
    e2fsck -fy \$D >/dev/null 2>&1; tune2fs -U random -L "$LEMEZ" \$D >/dev/null
    U=\$(blkid -c /dev/null -s UUID -o value \$D)
fi
mkdir -p "$MAPPA"
grep -q "\$U" /etc/fstab || echo "UUID=\$U $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload; mount -a; resize2fs \$D 2>/dev/null
df -h "$MAPPA"; ls -la "$MAPPA"
VEGE2
fi
# [PILLANATKEP] Pillanatkép dátummal
if [ -n "$PILLANATKEP" ]; then
    S=$(aws ec2 create-snapshot --volume-id "$V" --description "$LEMEZ $(date +%Y-%m-%d_%H%M)" --tag-specifications "ResourceType=snapshot,Tags=[{Key=Name,Value=$LEMEZ-$(date +%Y%m%d-%H%M)},{Key=Lemez,Value=$LEMEZ}]" --query SnapshotId --output text)
    echo "Pillanatkép: $S (várok, míg elkészül)"; aws ec2 wait snapshot-completed --snapshot-ids "$S"
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$I" --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State,Eszkoz:Attachments[0].Device}" --output table
aws ec2 describe-snapshots --owner-ids self --query "sort_by(Snapshots,&StartTime)[].{Azonosito:SnapshotId,Lemez:Tags[?Key=='Lemez']|[0].Value,GB:VolumeSize,Mikor:StartTime,Allapot:State}" --output table
PROBAVEGE
cat > 05_kepbol.sh <<'PROBAVEGE'
#!/bin/bash
# 05_lemez.sh - AWS: lemez (EBS) egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='proba1'                          # melyik géphez - a gép neve
LEMEZ='proba-adat2'                   # a lemez neve; ha még nincs, létrehozza
MERET_GB='6'                          # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
KEPBOL='proba-adat'                   # ha az új lemez egy másik lemez legutóbbi pillanatképéből készüljön - annak a lemeznek a neve
MAPPA='/adat2'                        # ha a gépen belül is használatba kell venni: formázás, csatolás - mappa
#PILLANATKEP='igen'                   # ha pillanatkép (snapshot) is kell róla
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] A gép és a zónája (a lemeznek ugyanabban a zónában kell lennie)
read -r I ZONA IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,Placement.AvailabilityZone,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
[ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $GEP"; exit 1; }
# [-] A lemez: ha már van, azt használja
V=$(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$LEMEZ" "Name=availability-zone,Values=$ZONA" --query 'Volumes[0].VolumeId' --output text)
if [ "$V" = None ]; then
    OPC=(--size "$MERET_GB")
    # [KEPBOL] A legutóbbi pillanatképből
    if [ -n "$KEPBOL" ]; then
        S=$(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$KEPBOL" Name=status,Values=completed --query 'sort_by(Snapshots,&StartTime)[-1].SnapshotId' --output text)
        [ "$S" = None ] && { echo "NINCS PILLANATKÉP: $KEPBOL"; exit 1; }
        OPC+=(--snapshot-id "$S"); echo "Pillanatképből: $S"
    fi
    V=$(aws ec2 create-volume "${OPC[@]}" --availability-zone "$ZONA" --volume-type gp3 --tag-specifications "ResourceType=volume,Tags=[{Key=Name,Value=$LEMEZ}]" --query VolumeId --output text)
    aws ec2 wait volume-available --volume-ids "$V"
fi
# [-] Növelés, ha a kért méret nagyobb
MOST=$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].Size' --output text)
if [ "$MERET_GB" -gt "$MOST" ]; then
    aws ec2 modify-volume --volume-id "$V" --size "$MERET_GB" >/dev/null && echo "Növelés: $MOST GB -> $MERET_GB GB"
    for k in $(seq 60); do
        a=$(aws ec2 describe-volumes-modifications --volume-ids "$V" --query 'VolumesModifications[0].ModificationState' --output text)
        case $a in optimizing|completed) break;; esac; sleep 5
    done
fi
# [-] Csatolás az első szabad eszköznévre
if [ "$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].State' --output text)" = available ]; then
    FOGLALT=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].BlockDeviceMappings[].DeviceName' --output text)
    for b in f g h i j k l m n o p; do [[ $FOGLALT == */dev/sd$b* ]] || break; done
    aws ec2 attach-volume --volume-id "$V" --instance-id "$I" --device "/dev/sd$b" >/dev/null
    aws ec2 wait volume-in-use --volume-ids "$V"
fi
# [MAPPA] A gépen belül: formázás (csak ha üres), csatolás, fstab, a fájlrendszer megnövelése
if [ -n "$MAPPA" ]; then
    ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${FH/None/ec2-user}@$IP" 'sudo bash -s' <<VEGE2
D=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${V/-/}
for i in \$(seq 30); do [ -e \$D ] && break; sleep 2; done
blkid \$D >/dev/null || mkfs.ext4 -q -L "$LEMEZ" \$D
# pillanatképből készült lemez: ugyanaz az azonosítója (UUID), mint az eredetinek - ha az is ezen a gépen van, kap egy újat
U=\$(blkid -c /dev/null -s UUID -o value \$D)
if [ \$(blkid -c /dev/null -t UUID="\$U" -o device | wc -l) -gt 1 ] && ! findmnt -n "\$(readlink -f \$D)" >/dev/null; then
    e2fsck -fy \$D >/dev/null 2>&1; tune2fs -U random -L "$LEMEZ" \$D >/dev/null
    U=\$(blkid -c /dev/null -s UUID -o value \$D)
fi
mkdir -p "$MAPPA"
grep -q "\$U" /etc/fstab || echo "UUID=\$U $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload; mount -a; resize2fs \$D 2>/dev/null
df -h "$MAPPA"; ls -la "$MAPPA"
VEGE2
fi
# [PILLANATKEP] Pillanatkép dátummal
if [ -n "$PILLANATKEP" ]; then
    S=$(aws ec2 create-snapshot --volume-id "$V" --description "$LEMEZ $(date +%Y-%m-%d_%H%M)" --tag-specifications "ResourceType=snapshot,Tags=[{Key=Name,Value=$LEMEZ-$(date +%Y%m%d-%H%M)},{Key=Lemez,Value=$LEMEZ}]" --query SnapshotId --output text)
    echo "Pillanatkép: $S (várok, míg elkészül)"; aws ec2 wait snapshot-completed --snapshot-ids "$S"
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$I" --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State,Eszkoz:Attachments[0].Device}" --output table
aws ec2 describe-snapshots --owner-ids self --query "sort_by(Snapshots,&StartTime)[].{Azonosito:SnapshotId,Lemez:Tags[?Key=='Lemez']|[0].Value,GB:VolumeSize,Mikor:StartTime,Allapot:State}" --output table
PROBAVEGE
cat > 06_tarolo.sh <<'PROBAVEGE'
#!/bin/bash
# 06_tarolo.sh - AWS: tároló (S3): feltöltés, tömörített mentés, letöltés, weboldal, megosztás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
TAROLO='szk-proba'                    # a tároló neve: kisbetű, szám, kötőjel. A végére magától odakerül a fiókszám (egyedinek kell lennie)
FELTOLT='adat'                        # ha fájlt vagy mappát kell feltölteni - útvonal
#TOMORIT='igen'                       # ha a FELTOLT tömörítve, dátummal kerüljön fel (.tar.gz)
LETOLT='vissza'                        # ha a tároló tartalmát le is kell tölteni - mappa
VERZIOK='igen'                       # ha a felülírt, törölt fájlok régi változata is maradjon meg
TORLES_NAP='30'                      # ha a régi fájlok maguktól törlődjenek - hány nap után
WEBOLDAL='<h1>Szia!</h1>'            # ha nyilvános weboldal kell a tárolóból, ezzel a kezdőlappal
MEGOSZT='adat/feljegyzes.txt'         # ha egy feltöltött fájlt ideiglenes linkkel kell megosztani (24 óra) - fájl neve a tárolóban
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] A tároló; ha már van, azt használja
T="$TAROLO-$(aws sts get-caller-identity --query Account --output text)"
aws s3api head-bucket --bucket "$T" >/dev/null 2>&1 || aws s3 mb "s3://$T"
# [VERZIOK] Verziókövetés
[ -n "$VERZIOK" ] && aws s3api put-bucket-versioning --bucket "$T" --versioning-configuration Status=Enabled
# [FELTOLT] Feltöltés: fájl, mappa, vagy tömörítve
if [ -n "$FELTOLT" ]; then
    B=$(basename "$FELTOLT")
    if [ ! -e "$FELTOLT" ]; then echo "NINCS ILYEN: $FELTOLT"
    elif [ -n "$TOMORIT" ]; then
        F="${B}_$(date +%Y-%m-%d_%H%M%S).tar.gz"
        tar -C "$(dirname "$FELTOLT")" -czf "/tmp/$F" "$B" && tar -tzf "/tmp/$F" | head && aws s3 cp "/tmp/$F" "s3://$T/mentes/$F" --no-progress
    elif [ -d "$FELTOLT" ]; then aws s3 sync "$FELTOLT" "s3://$T/$B/" --no-progress
    else aws s3 cp "$FELTOLT" "s3://$T/$B" --no-progress
    fi
fi
# [TORLES_NAP] Régi fájlok törlése
[ -n "$TORLES_NAP" ] && aws s3api put-bucket-lifecycle-configuration --bucket "$T" --lifecycle-configuration "{\"Rules\":[{\"ID\":\"regiek\",\"Status\":\"Enabled\",\"Filter\":{\"Prefix\":\"\"},\"Expiration\":{\"Days\":$TORLES_NAP}}]}"
# [WEBOLDAL] Nyilvános weboldal: a tiltás kikapcsolása, olvasási jog mindenkinek
if [ -n "$WEBOLDAL" ]; then
    echo "<meta charset=\"utf-8\">$WEBOLDAL" > /tmp/index.html; aws s3 cp /tmp/index.html "s3://$T/index.html" --content-type text/html --no-progress
    aws s3api put-public-access-block --bucket "$T" --public-access-block-configuration BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false
    sleep 3
    aws s3api put-bucket-policy --bucket "$T" --policy "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::$T/*\"}]}"
    aws s3 website "s3://$T" --index-document index.html
    case $REGIO in us-east-1|us-west-?|eu-west-1|ap-southeast-[12]|ap-northeast-1|sa-east-1) CIM="http://$T.s3-website-$REGIO.amazonaws.com";; *) CIM="http://$T.s3-website.$REGIO.amazonaws.com";; esac
fi
# [LETOLT] Letöltés
[ -n "$LETOLT" ] && mkdir -p "$LETOLT" && aws s3 sync "s3://$T" "$LETOLT" --no-progress
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
echo "Tároló: $T"
aws s3 ls "s3://$T" --recursive --summarize --human-readable
# [VERZIOK] A verziókövetés állapota
[ -n "$VERZIOK" ] && aws s3api get-bucket-versioning --bucket "$T" --output text
# [WEBOLDAL] A weboldal
[ -n "$WEBOLDAL" ] && echo "Weboldal: $CIM" && curl -s -m 10 "$CIM"
# [MEGOSZT] Ideiglenes link, 24 óráig (Learner Labban a labor végéig) jó
[ -n "$MEGOSZT" ] && aws s3 presign "s3://$T/$MEGOSZT" --expires-in 86400
# [LETOLT] A letöltött fájlok
[ -n "$LETOLT" ] && find "$LETOLT" -type f | head -20
PROBAVEGE
cat > 06_tomorit.sh <<'PROBAVEGE'
#!/bin/bash
# 06_tarolo.sh - AWS: tároló (S3): feltöltés, tömörített mentés, letöltés, weboldal, megosztás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
TAROLO='szk-proba'                    # a tároló neve: kisbetű, szám, kötőjel. A végére magától odakerül a fiókszám (egyedinek kell lennie)
FELTOLT='adat'                        # ha fájlt vagy mappát kell feltölteni - útvonal
TOMORIT='igen'                       # ha a FELTOLT tömörítve, dátummal kerüljön fel (.tar.gz)
#LETOLT='/home/cloudshell-user/vissza' # ha a tároló tartalmát le is kell tölteni - mappa
#VERZIOK='igen'                       # ha a felülírt, törölt fájlok régi változata is maradjon meg
#TORLES_NAP='30'                      # ha a régi fájlok maguktól törlődjenek - hány nap után
#WEBOLDAL='<h1>Szia!</h1>'            # ha nyilvános weboldal kell a tárolóból, ezzel a kezdőlappal
#MEGOSZT='feljegyzes.txt'             # ha egy feltöltött fájlt ideiglenes linkkel kell megosztani (24 óra) - fájl neve a tárolóban
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] A tároló; ha már van, azt használja
T="$TAROLO-$(aws sts get-caller-identity --query Account --output text)"
aws s3api head-bucket --bucket "$T" >/dev/null 2>&1 || aws s3 mb "s3://$T"
# [VERZIOK] Verziókövetés
[ -n "$VERZIOK" ] && aws s3api put-bucket-versioning --bucket "$T" --versioning-configuration Status=Enabled
# [FELTOLT] Feltöltés: fájl, mappa, vagy tömörítve
if [ -n "$FELTOLT" ]; then
    B=$(basename "$FELTOLT")
    if [ ! -e "$FELTOLT" ]; then echo "NINCS ILYEN: $FELTOLT"
    elif [ -n "$TOMORIT" ]; then
        F="${B}_$(date +%Y-%m-%d_%H%M%S).tar.gz"
        tar -C "$(dirname "$FELTOLT")" -czf "/tmp/$F" "$B" && tar -tzf "/tmp/$F" | head && aws s3 cp "/tmp/$F" "s3://$T/mentes/$F" --no-progress
    elif [ -d "$FELTOLT" ]; then aws s3 sync "$FELTOLT" "s3://$T/$B/" --no-progress
    else aws s3 cp "$FELTOLT" "s3://$T/$B" --no-progress
    fi
fi
# [TORLES_NAP] Régi fájlok törlése
[ -n "$TORLES_NAP" ] && aws s3api put-bucket-lifecycle-configuration --bucket "$T" --lifecycle-configuration "{\"Rules\":[{\"ID\":\"regiek\",\"Status\":\"Enabled\",\"Filter\":{\"Prefix\":\"\"},\"Expiration\":{\"Days\":$TORLES_NAP}}]}"
# [WEBOLDAL] Nyilvános weboldal: a tiltás kikapcsolása, olvasási jog mindenkinek
if [ -n "$WEBOLDAL" ]; then
    echo "<meta charset=\"utf-8\">$WEBOLDAL" > /tmp/index.html; aws s3 cp /tmp/index.html "s3://$T/index.html" --content-type text/html --no-progress
    aws s3api put-public-access-block --bucket "$T" --public-access-block-configuration BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false
    sleep 3
    aws s3api put-bucket-policy --bucket "$T" --policy "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::$T/*\"}]}"
    aws s3 website "s3://$T" --index-document index.html
    case $REGIO in us-east-1|us-west-?|eu-west-1|ap-southeast-[12]|ap-northeast-1|sa-east-1) CIM="http://$T.s3-website-$REGIO.amazonaws.com";; *) CIM="http://$T.s3-website.$REGIO.amazonaws.com";; esac
fi
# [LETOLT] Letöltés
[ -n "$LETOLT" ] && mkdir -p "$LETOLT" && aws s3 sync "s3://$T" "$LETOLT" --no-progress
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
echo "Tároló: $T"
aws s3 ls "s3://$T" --recursive --summarize --human-readable
# [VERZIOK] A verziókövetés állapota
[ -n "$VERZIOK" ] && aws s3api get-bucket-versioning --bucket "$T" --output text
# [WEBOLDAL] A weboldal
[ -n "$WEBOLDAL" ] && echo "Weboldal: $CIM" && curl -s -m 10 "$CIM"
# [MEGOSZT] Ideiglenes link, 24 óráig (Learner Labban a labor végéig) jó
[ -n "$MEGOSZT" ] && aws s3 presign "s3://$T/$MEGOSZT" --expires-in 86400
# [LETOLT] A letöltött fájlok
[ -n "$LETOLT" ] && find "$LETOLT" -type f | head -20
PROBAVEGE
cat > 09_figyeles.sh <<'PROBAVEGE'
#!/bin/bash
# 09_figyeles.sh - AWS: figyelés, riasztás (CloudWatch, SNS). Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='proba1'                          # melyik gépet figyelje - a neve
CPU='70'                              # riasszon, ha a processzor ennyi % fölött van 10 percig
#EMAIL='valaki@pelda.hu'              # ha e-mailt is küldjön (a levélben egyszer rá kell kattintani a megerősítésre)
KIESES='igen'                        # ha azt is jelezze, ha a gép nem válaszol
LEALLIT='igen'                       # ha a tétlen gépet állítsa le: 1 órán át 2 % alatt (pénzt takarít meg)
NAPLO='igen'                         # ha a gép processzorának utolsó 3 órája is kell, 5 percenként
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
I=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running,stopped --query 'Reservations[0].Instances[0].InstanceId' --output text)
[ "$I" = None ] && { echo "NINCS ILYEN GÉP: $GEP"; exit 1; }
# [-] Értesítési téma (SNS): ide küldi a riasztást
TEMA=$(aws sns create-topic --name riasztas --query TopicArn --output text)
# [EMAIL] Feliratkozás e-maillel
if [ -n "$EMAIL" ] && [ "$(aws sns list-subscriptions-by-topic --topic-arn "$TEMA" --query "length(Subscriptions[?Endpoint=='$EMAIL'])" --output text)" = 0 ]; then
    aws sns subscribe --topic-arn "$TEMA" --protocol email --notification-endpoint "$EMAIL" >/dev/null && echo "Nézd meg a leveleidet: Confirm subscription"
fi
# [-] Riasztás: magas processzorterhelés
aws cloudwatch put-metric-alarm --alarm-name "$GEP-cpu" --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$I" \
    --statistic Average --period 300 --evaluation-periods 2 --threshold "$CPU" --comparison-operator GreaterThanThreshold --alarm-actions "$TEMA"
# [KIESES] A gép vagy az AWS-hardver nem válaszol
[ -n "$KIESES" ] && aws cloudwatch put-metric-alarm --alarm-name "$GEP-kieses" --namespace AWS/EC2 --metric-name StatusCheckFailed --dimensions "Name=InstanceId,Value=$I" \
    --statistic Maximum --period 60 --evaluation-periods 2 --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold --alarm-actions "$TEMA"
# [LEALLIT] A tétlen gép leállítása
[ -n "$LEALLIT" ] && aws cloudwatch put-metric-alarm --alarm-name "$GEP-tetlen" --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$I" \
    --statistic Average --period 300 --evaluation-periods 12 --threshold 2 --comparison-operator LessThanThreshold --alarm-actions "arn:aws:automate:$REGIO:ec2:stop"
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws cloudwatch describe-alarms --alarm-name-prefix "$GEP-" --query 'MetricAlarms[].{Nev:AlarmName,Mit:MetricName,Mikor:ComparisonOperator,Hatar:Threshold,Allapot:StateValue}' --output table
# [NAPLO] Az elmúlt 3 óra
[ -n "$NAPLO" ] && aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$I" --start-time "$(date -u -d '3 hours ago' +%Y-%m-%dT%H:%M:%SZ)" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 300 --statistics Average Maximum --query 'sort_by(Datapoints,&Timestamp)[].{Mikor:Timestamp,Atlag:Average,Max:Maximum}' --output table
PROBAVEGE
cat > 10_fuggveny.sh <<'PROBAVEGE'
#!/bin/bash
# 10_fuggveny.sh - AWS: szerver nélküli függvény (Lambda): kód, futtatás, webcím, időzítés. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba-udvozlo'                   # a függvény neve
SZEREPKOR='LabRole'                   # az IAM-szerepkör, amivel fut (Learner Labban: LabRole)
UZENET='Szia'                         # amit a függvény visszaad
#KOD='kod.py'                         # ha saját Python-kód kell - fájl, benne: def handler(event, context):
WEBCIM='igen'                        # ha böngészőből is meghívható legyen
IDOZITES='rate(5 minutes)'           # ha magától is fusson - rate(5 minutes) · cron(0 2 * * ? *)
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
FIOK=$(aws sts get-caller-identity --query Account --output text)
# [-] A kód ZIP-be csomagolva
M=$(mktemp -d)
cat > "$M/fuggveny.py" <<VEGE2
import datetime
def handler(event, context):
    print("Meghívtak:", event)
    return {"statusCode": 200, "headers": {"Content-Type": "text/plain; charset=utf-8"}, "body": "$UZENET, most " + datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S") + " van."}
VEGE2
# [KOD] Saját kód
[ -n "$KOD" ] && cp "$KOD" "$M/fuggveny.py"
python3 -c "import zipfile; zipfile.ZipFile('$M/f.zip','w').write('$M/fuggveny.py','fuggveny.py')"
# [-] Létrehozás; ha már van, csak a kódját cseréli
if aws lambda get-function --function-name "$NEV" >/dev/null 2>&1; then
    aws lambda update-function-code --function-name "$NEV" --zip-file "fileb://$M/f.zip" >/dev/null
    aws lambda wait function-updated --function-name "$NEV"
else
    R=$(aws iam get-role --role-name "$SZEREPKOR" --query Role.Arn --output text 2>/dev/null)
    [ -z "$R" ] && { echo "NINCS ILYEN IAM-SZEREPKÖR: $SZEREPKOR"; exit 1; }
    aws lambda create-function --function-name "$NEV" --runtime python3.13 --handler fuggveny.handler --timeout 10 \
        --role "$R" --zip-file "fileb://$M/f.zip" >/dev/null || exit 1
    aws lambda wait function-active --function-name "$NEV"
fi
# [WEBCIM] Webcím bejelentkezés nélkül
if [ -n "$WEBCIM" ]; then
    aws lambda get-function-url-config --function-name "$NEV" >/dev/null 2>&1 || aws lambda create-function-url-config --function-name "$NEV" --auth-type NONE >/dev/null
    aws lambda add-permission --function-name "$NEV" --statement-id url1 --action lambda:InvokeFunctionUrl --principal '*' --function-url-auth-type NONE >/dev/null 2>&1
    aws lambda add-permission --function-name "$NEV" --statement-id url2 --action lambda:InvokeFunction --principal '*' --invoked-via-function-url >/dev/null 2>&1
fi
# [IDOZITES] Időzítés (EventBridge)
if [ -n "$IDOZITES" ]; then
    SZ=$(aws events put-rule --name "$NEV-idozites" --schedule-expression "$IDOZITES" --query RuleArn --output text)
    aws lambda add-permission --function-name "$NEV" --statement-id idozites --action lambda:InvokeFunction --principal events.amazonaws.com --source-arn "$SZ" >/dev/null 2>&1
    aws events put-targets --rule "$NEV-idozites" --targets "Id=1,Arn=arn:aws:lambda:$REGIO:$FIOK:function:$NEV" >/dev/null
fi
# [-] Ellenőrzés: meghívás
echo '== ELLENŐRZÉS =='
aws lambda invoke --function-name "$NEV" "$M/ki.json" --query StatusCode --output text; python3 -c "import json; print(json.load(open('$M/ki.json')))" 2>/dev/null || cat "$M/ki.json"
aws lambda list-functions --query 'Functions[].{Nev:FunctionName,Nyelv:Runtime,Memoria:MemorySize,Modositva:LastModified}' --output table
# [WEBCIM] A webcím
[ -n "$WEBCIM" ] && U=$(aws lambda get-function-url-config --function-name "$NEV" --query FunctionUrl --output text) && echo "Böngészőben: $U" && sleep 3 && curl -s -m 10 "$U" && echo
# [IDOZITES] Az időzítés
[ -n "$IDOZITES" ] && aws events list-rules --name-prefix "$NEV" --query 'Rules[].{Nev:Name,Mikor:ScheduleExpression,Allapot:State}' --output table
rm -rf "$M"
PROBAVEGE
cat > 10_ujra.sh <<'PROBAVEGE'
#!/bin/bash
# 10_fuggveny.sh - AWS: szerver nélküli függvény (Lambda): kód, futtatás, webcím, időzítés. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba-udvozlo'                   # a függvény neve
SZEREPKOR='LabRole'                   # az IAM-szerepkör, amivel fut (Learner Labban: LabRole)
UZENET='Szia'                         # amit a függvény visszaad
KOD='kod.py'                          # ha saját Python-kód kell - fájl, benne: def handler(event, context):
#WEBCIM='igen'                        # ha böngészőből is meghívható legyen
#IDOZITES='rate(5 minutes)'           # ha magától is fusson - rate(5 minutes) · cron(0 2 * * ? *)
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
FIOK=$(aws sts get-caller-identity --query Account --output text)
# [-] A kód ZIP-be csomagolva
M=$(mktemp -d)
cat > "$M/fuggveny.py" <<VEGE2
import datetime
def handler(event, context):
    print("Meghívtak:", event)
    return {"statusCode": 200, "headers": {"Content-Type": "text/plain; charset=utf-8"}, "body": "$UZENET, most " + datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S") + " van."}
VEGE2
# [KOD] Saját kód
[ -n "$KOD" ] && cp "$KOD" "$M/fuggveny.py"
python3 -c "import zipfile; zipfile.ZipFile('$M/f.zip','w').write('$M/fuggveny.py','fuggveny.py')"
# [-] Létrehozás; ha már van, csak a kódját cseréli
if aws lambda get-function --function-name "$NEV" >/dev/null 2>&1; then
    aws lambda update-function-code --function-name "$NEV" --zip-file "fileb://$M/f.zip" >/dev/null
    aws lambda wait function-updated --function-name "$NEV"
else
    R=$(aws iam get-role --role-name "$SZEREPKOR" --query Role.Arn --output text 2>/dev/null)
    [ -z "$R" ] && { echo "NINCS ILYEN IAM-SZEREPKÖR: $SZEREPKOR"; exit 1; }
    aws lambda create-function --function-name "$NEV" --runtime python3.13 --handler fuggveny.handler --timeout 10 \
        --role "$R" --zip-file "fileb://$M/f.zip" >/dev/null || exit 1
    aws lambda wait function-active --function-name "$NEV"
fi
# [WEBCIM] Webcím bejelentkezés nélkül
if [ -n "$WEBCIM" ]; then
    aws lambda get-function-url-config --function-name "$NEV" >/dev/null 2>&1 || aws lambda create-function-url-config --function-name "$NEV" --auth-type NONE >/dev/null
    aws lambda add-permission --function-name "$NEV" --statement-id url1 --action lambda:InvokeFunctionUrl --principal '*' --function-url-auth-type NONE >/dev/null 2>&1
    aws lambda add-permission --function-name "$NEV" --statement-id url2 --action lambda:InvokeFunction --principal '*' --invoked-via-function-url >/dev/null 2>&1
fi
# [IDOZITES] Időzítés (EventBridge)
if [ -n "$IDOZITES" ]; then
    SZ=$(aws events put-rule --name "$NEV-idozites" --schedule-expression "$IDOZITES" --query RuleArn --output text)
    aws lambda add-permission --function-name "$NEV" --statement-id idozites --action lambda:InvokeFunction --principal events.amazonaws.com --source-arn "$SZ" >/dev/null 2>&1
    aws events put-targets --rule "$NEV-idozites" --targets "Id=1,Arn=arn:aws:lambda:$REGIO:$FIOK:function:$NEV" >/dev/null
fi
# [-] Ellenőrzés: meghívás
echo '== ELLENŐRZÉS =='
aws lambda invoke --function-name "$NEV" "$M/ki.json" --query StatusCode --output text; python3 -c "import json; print(json.load(open('$M/ki.json')))" 2>/dev/null || cat "$M/ki.json"
aws lambda list-functions --query 'Functions[].{Nev:FunctionName,Nyelv:Runtime,Memoria:MemorySize,Modositva:LastModified}' --output table
# [WEBCIM] A webcím
[ -n "$WEBCIM" ] && U=$(aws lambda get-function-url-config --function-name "$NEV" --query FunctionUrl --output text) && echo "Böngészőben: $U" && sleep 3 && curl -s -m 10 "$U" && echo
# [IDOZITES] Az időzítés
[ -n "$IDOZITES" ] && aws events list-rules --name-prefix "$NEV" --query 'Rules[].{Nev:Name,Mikor:ScheduleExpression,Allapot:State}' --output table
rm -rf "$M"
PROBAVEGE
cat > 12_tavoli.sh <<'PROBAVEGE'
#!/bin/bash
# 12_tavoli.sh - AWS: parancs vagy saját szkript futtatása a felhőben lévő gépeken, az eredmény fájlba. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEPEK='proba1 proba3'                 # melyik gépeken - nevek szóközzel
PARANCS='hostname; uptime; free -h; df -h /; ip -br a'   # mit futtasson rajtuk (rootként)
#SZKRIPT='23_rendszerinfo.sh'         # ha egy egész szkript fusson - fájl (a Bash-jegyzet bármelyik blokkja jó)
#SSM='igen'                           # ha nincs nyitva a 22-es port: SSH helyett Systems Manager (a gépnek LabInstanceProfile kell)
TAROLOBA='szk-proba'                  # ha az eredmény tömörítve S3-ba is kerüljön - a 6. blokk tárolójának neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
KI="eredmeny_$(date +%Y-%m-%d_%H%M)"; mkdir -p "$KI"
printf '#!/bin/bash\n%s\n' "$PARANCS" > "$KI/futtat.sh"
# [SZKRIPT] Egész szkript
[ -n "$SZKRIPT" ] && cp "$SZKRIPT" "$KI/futtat.sh"
# [GEPEK PARANCS] Gépenként: a cím lekérdezése, belépés, futtatás, az eredmény fájlba
for g in $GEPEK; do
    read -r I IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$g" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
    [ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $g"; continue; }
    echo "=== $g ($I)"
    # [SSM] Systems Manager: SSH és kulcs nélkül
    if [ -n "$SSM" ]; then
        P=$(python3 -c 'import json,sys; print(json.dumps({"commands": open(sys.argv[1]).read().split("\n")}))' "$KI/futtat.sh")
        C=$(aws ssm send-command --instance-ids "$I" --document-name AWS-RunShellScript --parameters "$P" --query Command.CommandId --output text) || continue
        aws ssm wait command-executed --command-id "$C" --instance-id "$I" 2>/dev/null
        aws ssm get-command-invocation --command-id "$C" --instance-id "$I" --query '[StandardOutputContent,StandardErrorContent]' --output text | tee "$KI/$g.txt"
        continue
    fi
    ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10 "${FH/None/ec2-user}@$IP" 'sudo bash -s' < "$KI/futtat.sh" 2>&1 | tee "$KI/$g.txt"
done
# [TAROLOBA] Tömörítve az S3-tárolóba
if [ -n "$TAROLOBA" ]; then
    tar -czf "$KI.tar.gz" "$KI" && aws s3 cp "$KI.tar.gz" "s3://$TAROLOBA-$(aws sts get-caller-identity --query Account --output text)/eredmenyek/" --no-progress
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
ls -lh "$KI"
PROBAVEGE
cat > 12_ssm.sh <<'PROBAVEGE'
#!/bin/bash
# 12_tavoli.sh - AWS: parancs vagy saját szkript futtatása a felhőben lévő gépeken, az eredmény fájlba. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEPEK='proba1'                        # melyik gépeken - nevek szóközzel
PARANCS='hostname; uptime; free -h; df -h /; ip -br a'   # mit futtasson rajtuk (rootként)
#SZKRIPT='23_rendszerinfo.sh'         # ha egy egész szkript fusson - fájl (a Bash-jegyzet bármelyik blokkja jó)
SSM='igen'                           # ha nincs nyitva a 22-es port: SSH helyett Systems Manager (a gépnek LabInstanceProfile kell)
#TAROLOBA='szk-vizsga'                # ha az eredmény tömörítve S3-ba is kerüljön - a 6. blokk tárolójának neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
KI="eredmeny_$(date +%Y-%m-%d_%H%M)"; mkdir -p "$KI"
printf '#!/bin/bash\n%s\n' "$PARANCS" > "$KI/futtat.sh"
# [SZKRIPT] Egész szkript
[ -n "$SZKRIPT" ] && cp "$SZKRIPT" "$KI/futtat.sh"
# [GEPEK PARANCS] Gépenként: a cím lekérdezése, belépés, futtatás, az eredmény fájlba
for g in $GEPEK; do
    read -r I IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$g" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
    [ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $g"; continue; }
    echo "=== $g ($I)"
    # [SSM] Systems Manager: SSH és kulcs nélkül
    if [ -n "$SSM" ]; then
        P=$(python3 -c 'import json,sys; print(json.dumps({"commands": open(sys.argv[1]).read().split("\n")}))' "$KI/futtat.sh")
        C=$(aws ssm send-command --instance-ids "$I" --document-name AWS-RunShellScript --parameters "$P" --query Command.CommandId --output text) || continue
        aws ssm wait command-executed --command-id "$C" --instance-id "$I" 2>/dev/null
        aws ssm get-command-invocation --command-id "$C" --instance-id "$I" --query '[StandardOutputContent,StandardErrorContent]' --output text | tee "$KI/$g.txt"
        continue
    fi
    ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10 "${FH/None/ec2-user}@$IP" 'sudo bash -s' < "$KI/futtat.sh" 2>&1 | tee "$KI/$g.txt"
done
# [TAROLOBA] Tömörítve az S3-tárolóba
if [ -n "$TAROLOBA" ]; then
    tar -czf "$KI.tar.gz" "$KI" && aws s3 cp "$KI.tar.gz" "s3://$TAROLOBA-$(aws sts get-caller-identity --query Account --output text)/eredmenyek/" --no-progress
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
ls -lh "$KI"
PROBAVEGE
cat > 01_adatok.sh <<'PROBAVEGE'
#!/bin/bash
# 01_adatok.sh - AWS: a felhőben lévő dolgok fő adatai. Semmit nem változtat, bármikor futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEPEK='igen'                         # ha a virtuális gépek kellenek: név, típus, állapot, címek
TERHELES='igen'                      # ha a gépek processzorterhelése is kell (az elmúlt óra átlaga)
LEMEZEK='igen'                       # ha a lemezek kellenek: méret, melyik géphez tartozik
HALOZAT='igen'                       # ha a hálózat kell: VPC-k és alhálózatok
TUZFAL='igen'                        # ha a nyitott portok kellenek (security groupok)
TAROLOK='igen'                       # ha az S3-tárolók kellenek: fájlok száma, méret
ADATBAZISOK='igen'                   # ha az RDS-adatbázisok kellenek
FELHASZNALOK='igen'                  # ha az IAM-felhasználók kellenek
CSV='gepek.csv'                      # ha a gépek listája CSV-fájlba is kell - fájlnév
TOMORIT='adatok.tar.gz'              # ha az eredmény tömörítve is kell - fájlnév
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gyujt(){
echo "== FIÓK, RÉGIÓ ($(date '+%Y-%m-%d %H:%M')) =="
aws sts get-caller-identity --query '{Fiok:Account,Ki:Arn}' --output table
echo "Régió: $REGIO"
# [GEPEK] Virtuális gépek (EC2)
if [ -n "$GEPEK" ]; then
    echo '== VIRTUÁLIS GÉPEK =='
    aws ec2 describe-instances --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Tipus:InstanceType,Allapot:State.Name,Kulso:PublicIpAddress,Belso:PrivateIpAddress,Zona:Placement.AvailabilityZone}" --output table
fi
# [TERHELES] Processzor az elmúlt órában
if [ -n "$TERHELES" ]; then
    echo '== PROCESSZOR, AZ ELMÚLT ÓRA ÁTLAGA =='
    for i in $(aws ec2 describe-instances --filters Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text); do
        c=$(aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$i" --start-time "$(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ)" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 3600 --statistics Average --query 'Datapoints[0].Average' --output text)
        echo "$i  $c %"
    done
fi
# [LEMEZEK] Lemezek (EBS)
if [ -n "$LEMEZEK" ]; then
    echo '== LEMEZEK =='
    aws ec2 describe-volumes --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Tipus:VolumeType,Allapot:State,Gep:Attachments[0].InstanceId}" --output table
fi
# [HALOZAT] Hálózatok (VPC) és alhálózatok
if [ -n "$HALOZAT" ]; then
    echo '== HÁLÓZATOK =='
    aws ec2 describe-vpcs --query "Vpcs[].{Nev:Tags[?Key=='Name']|[0].Value,VPC:VpcId,Cim:CidrBlock,Alap:IsDefault}" --output table
    aws ec2 describe-subnets --query "Subnets[].{Nev:Tags[?Key=='Name']|[0].Value,Alhalozat:SubnetId,VPC:VpcId,Cim:CidrBlock,Zona:AvailabilityZone,Nyilvanos:MapPublicIpOnLaunch}" --output table
fi
# [TUZFAL] Nyitott portok csoportonként
if [ -n "$TUZFAL" ]; then
    echo '== NYITOTT PORTOK =='
    aws ec2 describe-security-groups --query 'SecurityGroups[].[GroupId,GroupName]' --output text | while read -r i n; do
        echo "-- $n ($i)"
        aws ec2 describe-security-groups --group-ids "$i" --query "SecurityGroups[0].IpPermissions[].{Protokoll:IpProtocol,Tol:FromPort,Ig:ToPort,Honnan:join(', ', [IpRanges[].CidrIp, UserIdGroupPairs[].GroupId][])}" --output table
    done
fi
# [TAROLOK] Tárolók (S3)
if [ -n "$TAROLOK" ]; then
    echo '== S3-TÁROLÓK =='
    for b in $(aws s3api list-buckets --query 'Buckets[].Name' --output text); do
        [ "$b" = None ] && continue
        echo "$b $(aws s3 ls "s3://$b" --recursive --summarize --human-readable | tail -2 | tr -s ' \n' ' ')"
    done
fi
# [ADATBAZISOK] Adatbázisok (RDS)
if [ -n "$ADATBAZISOK" ]; then
    echo '== ADATBÁZISOK =='
    aws rds describe-db-instances --query 'DBInstances[].{Nev:DBInstanceIdentifier,Motor:Engine,Meret:DBInstanceClass,GB:AllocatedStorage,Allapot:DBInstanceStatus,Cim:Endpoint.Address}' --output table
fi
# [FELHASZNALOK] Felhasználók (IAM)
if [ -n "$FELHASZNALOK" ]; then
    echo '== FELHASZNÁLÓK =='
    aws iam list-users --query 'Users[].{Nev:UserName,Letrehozva:CreateDate}' --output table
fi
# [-] Mindez a képernyőre és fájlba is
}
gyujt 2>&1 | tee adatok.txt
# [CSV] A gépek listája CSV-be
if [ -n "$CSV" ]; then
    echo 'Nev;Azonosito;Tipus;Allapot;KulsoIP;BelsoIP' > "$CSV"
    aws ec2 describe-instances --query "Reservations[].Instances[].[Tags[?Key=='Name']|[0].Value,InstanceId,InstanceType,State.Name,PublicIpAddress,PrivateIpAddress]" --output text | tr '\t' ';' >> "$CSV"
    cat "$CSV"
fi
# [TOMORIT] Az eredmény tömörítve
[ -n "$TOMORIT" ] && tar -czf "$TOMORIT" adatok.txt $CSV && tar -tzf "$TOMORIT"
# [-] A kész fájlok
ls -lh adatok.txt $CSV $TOMORIT
PROBAVEGE
cat > 13_leallit.sh <<'PROBAVEGE'
#!/bin/bash
# 13_torles.sh - AWS: leállítás, indítás, törlés. Alapból csak megmutatja, mi fut; csak azt törli, amit bekapcsolsz.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
LEALLIT='proba3'                      # ha gépet kell leállítani (a lemeze megmarad) - nevek szóközzel
#INDIT='web1'                         # ha leállított gépet kell elindítani - nevek szóközzel
#GEP_TORLES='web1 web2'               # ha gépet kell véglegesen törölni, a fix címével együtt - nevek szóközzel
#LEMEZ_TORLES='adat'                  # ha lemezt és a pillanatképeit kell törölni - nevek szóközzel
#TERHELES_TORLES='bolt'               # ha a 8. blokk elosztóját és gépeit kell törölni - a neve
#ADATBAZIS_TORLES='vizsga-db'         # ha RDS-adatbázist kell törölni - a neve
#DB_KEP_TORLES='vizsga-db'            # ha az adatbázis kézzel készített pillanatképei sem kellenek - az adatbázis neve
#TAROLO_TORLES='szk-vizsga'           # ha S3-tárolót kell törölni, minden fájljával - a neve (fiókszám nélkül)
#FUGGVENY_TORLES='udvozlo'            # ha Lambda-függvényt kell törölni - a neve
#HALOZAT_TORLES='vizsga'              # ha a 2. blokk hálózatát kell törölni (előbb a benne lévő gépeket!) - a PROJEKT neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gep(){ aws ec2 describe-instances --filters "Name=tag:Name,Values=$1" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text; }
# [LEALLIT] Leállítás
for n in $LEALLIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 stop-instances --instance-ids $i >/dev/null && aws ec2 wait instance-stopped --instance-ids $i && echo "Leállítva: $n"; done
# [INDIT] Indítás
for n in $INDIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 start-instances --instance-ids $i >/dev/null && aws ec2 wait instance-running --instance-ids $i && echo "Elindítva: $n"; done
# [TERHELES_TORLES] Skálázás, elosztó, célcsoport, sablon (ebben a sorrendben)
if [ -n "$TERHELES_TORLES" ]; then
    t=$TERHELES_TORLES
    aws autoscaling delete-auto-scaling-group --auto-scaling-group-name "$t-asg" --force-delete
    for k in $(seq 60); do [ "$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$t-asg" --query 'length(AutoScalingGroups)' --output text)" = 0 ] && break; sleep 10; done
    L=$(aws elbv2 describe-load-balancers --names "$t-lb" --query 'LoadBalancers[0].LoadBalancerArn' --output text 2>/dev/null)
    [ -n "$L" ] && aws elbv2 delete-load-balancer --load-balancer-arn "$L" && aws elbv2 wait load-balancers-deleted --load-balancer-arns "$L"
    G=$(aws elbv2 describe-target-groups --names "$t-tg" --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null)
    [ -n "$G" ] && for k in $(seq 12); do aws elbv2 delete-target-group --target-group-arn "$G" >/dev/null 2>&1 && break; sleep 10; done      # az elosztó törlése után még pár másodpercig foglalt
    aws ec2 delete-launch-template --launch-template-name "$t-sablon" >/dev/null; echo "Törölve: $t (elosztó, skálázás)"
fi
# [GEP_TORLES] Gépek törlése, fix címmel
for n in $GEP_TORLES; do
    i=$(gep "$n"); [ -n "$i" ] && aws ec2 terminate-instances --instance-ids $i >/dev/null && aws ec2 wait instance-terminated --instance-ids $i && echo "Törölve: $n"
    a=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
    [ "$a" != None ] && aws ec2 release-address --allocation-id "$a" && echo "Fix cím elengedve: $n"
done
# [LEMEZ_TORLES] Lemezek és pillanatképek
for n in $LEMEZ_TORLES; do
    for v in $(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$n" --query 'Volumes[].VolumeId' --output text); do
        [ "$(aws ec2 describe-volumes --volume-ids "$v" --query 'Volumes[0].State' --output text)" = in-use ] && aws ec2 detach-volume --volume-id "$v" >/dev/null && aws ec2 wait volume-available --volume-ids "$v"
        aws ec2 delete-volume --volume-id "$v" && echo "Lemez törölve: $n ($v)"
    done
    for s in $(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$n" --query 'Snapshots[].SnapshotId' --output text); do aws ec2 delete-snapshot --snapshot-id "$s" && echo "Pillanatkép törölve: $s"; done
done
# [ADATBAZIS_TORLES] Adatbázis, végső mentés nélkül
for n in $ADATBAZIS_TORLES; do aws rds delete-db-instance --db-instance-identifier "$n" --skip-final-snapshot --delete-automated-backups >/dev/null && echo "Törlöm, 5-10 perc: $n" && aws rds wait db-instance-deleted --db-instance-identifier "$n"; done
# [DB_KEP_TORLES] Az adatbázis kézi pillanatképei
for n in $DB_KEP_TORLES; do
    for s in $(aws rds describe-db-snapshots --db-instance-identifier "$n" --snapshot-type manual --query 'DBSnapshots[].DBSnapshotIdentifier' --output text); do aws rds delete-db-snapshot --db-snapshot-identifier "$s" >/dev/null && echo "Pillanatkép törölve: $s"; done
done
# [TAROLO_TORLES] Tároló, minden fájllal és régi verzióval
for n in $TAROLO_TORLES; do
    b="$n-$(aws sts get-caller-identity --query Account --output text)"; aws s3 rm "s3://$b" --recursive --quiet
    for w in Versions DeleteMarkers; do
        aws s3api list-object-versions --bucket "$b" --query "$w[].[Key,VersionId]" --output text 2>/dev/null | while IFS=$'\t' read -r k v; do [ -n "$v" ] && [ "$k" != None ] && aws s3api delete-object --bucket "$b" --key "$k" --version-id "$v" >/dev/null; done
    done
    aws s3api delete-bucket --bucket "$b" && echo "Tároló törölve: $b"
done
# [FUGGVENY_TORLES] Függvény és időzítése
for n in $FUGGVENY_TORLES; do
    aws events remove-targets --rule "$n-idozites" --ids 1 >/dev/null 2>&1; aws events delete-rule --name "$n-idozites" >/dev/null 2>&1
    aws lambda delete-function --function-name "$n" >/dev/null && echo "Függvény törölve: $n"
done
# [HALOZAT_TORLES] A saját hálózat minden része, a legbelsőtől kifelé
if [ -n "$HALOZAT_TORLES" ]; then
    V=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$HALOZAT_TORLES-vpc" --query 'Vpcs[0].VpcId' --output text); F="Name=vpc-id,Values=$V"
    for x in $(aws ec2 describe-nat-gateways --filter "$F" Name=state,Values=available --query 'NatGateways[].NatGatewayId' --output text); do aws ec2 delete-nat-gateway --nat-gateway-id "$x" >/dev/null; aws ec2 wait nat-gateway-deleted --nat-gateway-ids "$x"; done
    for x in $(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$HALOZAT_TORLES-nat-ip" --query 'Addresses[].AllocationId' --output text); do aws ec2 release-address --allocation-id "$x"; done
    aws rds delete-db-subnet-group --db-subnet-group-name "$HALOZAT_TORLES-db" 2>/dev/null
    for k in $(seq 60); do [ "$(aws ec2 describe-network-interfaces --filters "$F" --query 'length(NetworkInterfaces)' --output text)" = 0 ] && break; sleep 10; done
    for x in $(aws ec2 describe-route-tables --filters "$F" --query 'RouteTables[].Associations[?!Main].RouteTableAssociationId[]' --output text); do aws ec2 disassociate-route-table --association-id "$x"; done
    for x in $(aws ec2 describe-subnets --filters "$F" --query 'Subnets[].SubnetId' --output text); do aws ec2 delete-subnet --subnet-id "$x"; done
    for x in $(aws ec2 describe-route-tables --filters "$F" "Name=tag:Projekt,Values=$HALOZAT_TORLES" --query 'RouteTables[].RouteTableId' --output text); do aws ec2 delete-route-table --route-table-id "$x"; done
    for x in $(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$V" --query 'InternetGateways[].InternetGatewayId' --output text); do aws ec2 detach-internet-gateway --internet-gateway-id "$x" --vpc-id "$V"; aws ec2 delete-internet-gateway --internet-gateway-id "$x"; done
    for k in 1 2; do for x in $(aws ec2 describe-security-groups --filters "$F" --query "SecurityGroups[?GroupName!='default'].GroupId" --output text); do aws ec2 delete-security-group --group-id "$x" >/dev/null 2>&1; done; done
    aws ec2 delete-vpc --vpc-id "$V" && echo "Hálózat törölve: $HALOZAT_TORLES-vpc"
fi
# [-] Ellenőrzés: ami még fut vagy pénzbe kerül
echo '== ELLENŐRZÉS: AMI MÉG MEGVAN =='
aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Allapot:State.Name}" --output table
aws ec2 describe-volumes --query "Volumes[].{Lemez:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State}" --output table
aws ec2 describe-addresses --query 'Addresses[].{FixCim:PublicIp,Gep:InstanceId}' --output table
aws ec2 describe-nat-gateways --filter Name=state,Values=available,pending --query 'NatGateways[].{NAT:NatGatewayId,Allapot:State}' --output table
aws elbv2 describe-load-balancers --query 'LoadBalancers[].{Eloszto:LoadBalancerName,Allapot:State.Code}' --output table
aws rds describe-db-instances --query 'DBInstances[].{Adatbazis:DBInstanceIdentifier,Allapot:DBInstanceStatus}' --output table
aws rds describe-db-snapshots --snapshot-type manual --query 'DBSnapshots[].{AdatbazisKep:DBSnapshotIdentifier,Allapot:Status}' --output table
aws s3 ls
PROBAVEGE
cat > 13_indit.sh <<'PROBAVEGE'
#!/bin/bash
# 13_torles.sh - AWS: leállítás, indítás, törlés. Alapból csak megmutatja, mi fut; csak azt törli, amit bekapcsolsz.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
#LEALLIT='web1'                       # ha gépet kell leállítani (a lemeze megmarad) - nevek szóközzel
INDIT='proba3'                        # ha leállított gépet kell elindítani - nevek szóközzel
#GEP_TORLES='web1 web2'               # ha gépet kell véglegesen törölni, a fix címével együtt - nevek szóközzel
#LEMEZ_TORLES='adat'                  # ha lemezt és a pillanatképeit kell törölni - nevek szóközzel
#TERHELES_TORLES='bolt'               # ha a 8. blokk elosztóját és gépeit kell törölni - a neve
#ADATBAZIS_TORLES='vizsga-db'         # ha RDS-adatbázist kell törölni - a neve
#DB_KEP_TORLES='vizsga-db'            # ha az adatbázis kézzel készített pillanatképei sem kellenek - az adatbázis neve
#TAROLO_TORLES='szk-vizsga'           # ha S3-tárolót kell törölni, minden fájljával - a neve (fiókszám nélkül)
#FUGGVENY_TORLES='udvozlo'            # ha Lambda-függvényt kell törölni - a neve
#HALOZAT_TORLES='vizsga'              # ha a 2. blokk hálózatát kell törölni (előbb a benne lévő gépeket!) - a PROJEKT neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gep(){ aws ec2 describe-instances --filters "Name=tag:Name,Values=$1" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text; }
# [LEALLIT] Leállítás
for n in $LEALLIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 stop-instances --instance-ids $i >/dev/null && aws ec2 wait instance-stopped --instance-ids $i && echo "Leállítva: $n"; done
# [INDIT] Indítás
for n in $INDIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 start-instances --instance-ids $i >/dev/null && aws ec2 wait instance-running --instance-ids $i && echo "Elindítva: $n"; done
# [TERHELES_TORLES] Skálázás, elosztó, célcsoport, sablon (ebben a sorrendben)
if [ -n "$TERHELES_TORLES" ]; then
    t=$TERHELES_TORLES
    aws autoscaling delete-auto-scaling-group --auto-scaling-group-name "$t-asg" --force-delete
    for k in $(seq 60); do [ "$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$t-asg" --query 'length(AutoScalingGroups)' --output text)" = 0 ] && break; sleep 10; done
    L=$(aws elbv2 describe-load-balancers --names "$t-lb" --query 'LoadBalancers[0].LoadBalancerArn' --output text 2>/dev/null)
    [ -n "$L" ] && aws elbv2 delete-load-balancer --load-balancer-arn "$L" && aws elbv2 wait load-balancers-deleted --load-balancer-arns "$L"
    G=$(aws elbv2 describe-target-groups --names "$t-tg" --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null)
    [ -n "$G" ] && for k in $(seq 12); do aws elbv2 delete-target-group --target-group-arn "$G" >/dev/null 2>&1 && break; sleep 10; done      # az elosztó törlése után még pár másodpercig foglalt
    aws ec2 delete-launch-template --launch-template-name "$t-sablon" >/dev/null; echo "Törölve: $t (elosztó, skálázás)"
fi
# [GEP_TORLES] Gépek törlése, fix címmel
for n in $GEP_TORLES; do
    i=$(gep "$n"); [ -n "$i" ] && aws ec2 terminate-instances --instance-ids $i >/dev/null && aws ec2 wait instance-terminated --instance-ids $i && echo "Törölve: $n"
    a=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
    [ "$a" != None ] && aws ec2 release-address --allocation-id "$a" && echo "Fix cím elengedve: $n"
done
# [LEMEZ_TORLES] Lemezek és pillanatképek
for n in $LEMEZ_TORLES; do
    for v in $(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$n" --query 'Volumes[].VolumeId' --output text); do
        [ "$(aws ec2 describe-volumes --volume-ids "$v" --query 'Volumes[0].State' --output text)" = in-use ] && aws ec2 detach-volume --volume-id "$v" >/dev/null && aws ec2 wait volume-available --volume-ids "$v"
        aws ec2 delete-volume --volume-id "$v" && echo "Lemez törölve: $n ($v)"
    done
    for s in $(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$n" --query 'Snapshots[].SnapshotId' --output text); do aws ec2 delete-snapshot --snapshot-id "$s" && echo "Pillanatkép törölve: $s"; done
done
# [ADATBAZIS_TORLES] Adatbázis, végső mentés nélkül
for n in $ADATBAZIS_TORLES; do aws rds delete-db-instance --db-instance-identifier "$n" --skip-final-snapshot --delete-automated-backups >/dev/null && echo "Törlöm, 5-10 perc: $n" && aws rds wait db-instance-deleted --db-instance-identifier "$n"; done
# [DB_KEP_TORLES] Az adatbázis kézi pillanatképei
for n in $DB_KEP_TORLES; do
    for s in $(aws rds describe-db-snapshots --db-instance-identifier "$n" --snapshot-type manual --query 'DBSnapshots[].DBSnapshotIdentifier' --output text); do aws rds delete-db-snapshot --db-snapshot-identifier "$s" >/dev/null && echo "Pillanatkép törölve: $s"; done
done
# [TAROLO_TORLES] Tároló, minden fájllal és régi verzióval
for n in $TAROLO_TORLES; do
    b="$n-$(aws sts get-caller-identity --query Account --output text)"; aws s3 rm "s3://$b" --recursive --quiet
    for w in Versions DeleteMarkers; do
        aws s3api list-object-versions --bucket "$b" --query "$w[].[Key,VersionId]" --output text 2>/dev/null | while IFS=$'\t' read -r k v; do [ -n "$v" ] && [ "$k" != None ] && aws s3api delete-object --bucket "$b" --key "$k" --version-id "$v" >/dev/null; done
    done
    aws s3api delete-bucket --bucket "$b" && echo "Tároló törölve: $b"
done
# [FUGGVENY_TORLES] Függvény és időzítése
for n in $FUGGVENY_TORLES; do
    aws events remove-targets --rule "$n-idozites" --ids 1 >/dev/null 2>&1; aws events delete-rule --name "$n-idozites" >/dev/null 2>&1
    aws lambda delete-function --function-name "$n" >/dev/null && echo "Függvény törölve: $n"
done
# [HALOZAT_TORLES] A saját hálózat minden része, a legbelsőtől kifelé
if [ -n "$HALOZAT_TORLES" ]; then
    V=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$HALOZAT_TORLES-vpc" --query 'Vpcs[0].VpcId' --output text); F="Name=vpc-id,Values=$V"
    for x in $(aws ec2 describe-nat-gateways --filter "$F" Name=state,Values=available --query 'NatGateways[].NatGatewayId' --output text); do aws ec2 delete-nat-gateway --nat-gateway-id "$x" >/dev/null; aws ec2 wait nat-gateway-deleted --nat-gateway-ids "$x"; done
    for x in $(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$HALOZAT_TORLES-nat-ip" --query 'Addresses[].AllocationId' --output text); do aws ec2 release-address --allocation-id "$x"; done
    aws rds delete-db-subnet-group --db-subnet-group-name "$HALOZAT_TORLES-db" 2>/dev/null
    for k in $(seq 60); do [ "$(aws ec2 describe-network-interfaces --filters "$F" --query 'length(NetworkInterfaces)' --output text)" = 0 ] && break; sleep 10; done
    for x in $(aws ec2 describe-route-tables --filters "$F" --query 'RouteTables[].Associations[?!Main].RouteTableAssociationId[]' --output text); do aws ec2 disassociate-route-table --association-id "$x"; done
    for x in $(aws ec2 describe-subnets --filters "$F" --query 'Subnets[].SubnetId' --output text); do aws ec2 delete-subnet --subnet-id "$x"; done
    for x in $(aws ec2 describe-route-tables --filters "$F" "Name=tag:Projekt,Values=$HALOZAT_TORLES" --query 'RouteTables[].RouteTableId' --output text); do aws ec2 delete-route-table --route-table-id "$x"; done
    for x in $(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$V" --query 'InternetGateways[].InternetGatewayId' --output text); do aws ec2 detach-internet-gateway --internet-gateway-id "$x" --vpc-id "$V"; aws ec2 delete-internet-gateway --internet-gateway-id "$x"; done
    for k in 1 2; do for x in $(aws ec2 describe-security-groups --filters "$F" --query "SecurityGroups[?GroupName!='default'].GroupId" --output text); do aws ec2 delete-security-group --group-id "$x" >/dev/null 2>&1; done; done
    aws ec2 delete-vpc --vpc-id "$V" && echo "Hálózat törölve: $HALOZAT_TORLES-vpc"
fi
# [-] Ellenőrzés: ami még fut vagy pénzbe kerül
echo '== ELLENŐRZÉS: AMI MÉG MEGVAN =='
aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Allapot:State.Name}" --output table
aws ec2 describe-volumes --query "Volumes[].{Lemez:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State}" --output table
aws ec2 describe-addresses --query 'Addresses[].{FixCim:PublicIp,Gep:InstanceId}' --output table
aws ec2 describe-nat-gateways --filter Name=state,Values=available,pending --query 'NatGateways[].{NAT:NatGatewayId,Allapot:State}' --output table
aws elbv2 describe-load-balancers --query 'LoadBalancers[].{Eloszto:LoadBalancerName,Allapot:State.Code}' --output table
aws rds describe-db-instances --query 'DBInstances[].{Adatbazis:DBInstanceIdentifier,Allapot:DBInstanceStatus}' --output table
aws rds describe-db-snapshots --snapshot-type manual --query 'DBSnapshots[].{AdatbazisKep:DBSnapshotIdentifier,Allapot:Status}' --output table
aws s3 ls
PROBAVEGE
cat > 99_takaritas.sh <<'PROBAVEGE'
#!/bin/bash
# 13_torles.sh - AWS: leállítás, indítás, törlés. Alapból csak megmutatja, mi fut; csak azt törli, amit bekapcsolsz.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
#LEALLIT='web1'                       # ha gépet kell leállítani (a lemeze megmarad) - nevek szóközzel
#INDIT='web1'                         # ha leállított gépet kell elindítani - nevek szóközzel
GEP_TORLES='proba1 proba2 proba3'     # ha gépet kell véglegesen törölni, a fix címével együtt - nevek szóközzel
LEMEZ_TORLES='proba-adat proba-adat2' # ha lemezt és a pillanatképeit kell törölni - nevek szóközzel
#TERHELES_TORLES='bolt'               # ha a 8. blokk elosztóját és gépeit kell törölni - a neve
#ADATBAZIS_TORLES='vizsga-db'         # ha RDS-adatbázist kell törölni - a neve
#DB_KEP_TORLES='vizsga-db'            # ha az adatbázis kézzel készített pillanatképei sem kellenek - az adatbázis neve
TAROLO_TORLES='szk-proba'             # ha S3-tárolót kell törölni, minden fájljával - a neve (fiókszám nélkül)
FUGGVENY_TORLES='proba-udvozlo'       # ha Lambda-függvényt kell törölni - a neve
HALOZAT_TORLES='proba'                # ha a 2. blokk hálózatát kell törölni (előbb a benne lévő gépeket!) - a PROJEKT neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gep(){ aws ec2 describe-instances --filters "Name=tag:Name,Values=$1" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text; }
# [LEALLIT] Leállítás
for n in $LEALLIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 stop-instances --instance-ids $i >/dev/null && aws ec2 wait instance-stopped --instance-ids $i && echo "Leállítva: $n"; done
# [INDIT] Indítás
for n in $INDIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 start-instances --instance-ids $i >/dev/null && aws ec2 wait instance-running --instance-ids $i && echo "Elindítva: $n"; done
# [TERHELES_TORLES] Skálázás, elosztó, célcsoport, sablon (ebben a sorrendben)
if [ -n "$TERHELES_TORLES" ]; then
    t=$TERHELES_TORLES
    aws autoscaling delete-auto-scaling-group --auto-scaling-group-name "$t-asg" --force-delete
    for k in $(seq 60); do [ "$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$t-asg" --query 'length(AutoScalingGroups)' --output text)" = 0 ] && break; sleep 10; done
    L=$(aws elbv2 describe-load-balancers --names "$t-lb" --query 'LoadBalancers[0].LoadBalancerArn' --output text 2>/dev/null)
    [ -n "$L" ] && aws elbv2 delete-load-balancer --load-balancer-arn "$L" && aws elbv2 wait load-balancers-deleted --load-balancer-arns "$L"
    G=$(aws elbv2 describe-target-groups --names "$t-tg" --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null)
    [ -n "$G" ] && for k in $(seq 12); do aws elbv2 delete-target-group --target-group-arn "$G" >/dev/null 2>&1 && break; sleep 10; done      # az elosztó törlése után még pár másodpercig foglalt
    aws ec2 delete-launch-template --launch-template-name "$t-sablon" >/dev/null; echo "Törölve: $t (elosztó, skálázás)"
fi
# [GEP_TORLES] Gépek törlése, fix címmel
for n in $GEP_TORLES; do
    i=$(gep "$n"); [ -n "$i" ] && aws ec2 terminate-instances --instance-ids $i >/dev/null && aws ec2 wait instance-terminated --instance-ids $i && echo "Törölve: $n"
    a=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
    [ "$a" != None ] && aws ec2 release-address --allocation-id "$a" && echo "Fix cím elengedve: $n"
done
# [LEMEZ_TORLES] Lemezek és pillanatképek
for n in $LEMEZ_TORLES; do
    for v in $(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$n" --query 'Volumes[].VolumeId' --output text); do
        [ "$(aws ec2 describe-volumes --volume-ids "$v" --query 'Volumes[0].State' --output text)" = in-use ] && aws ec2 detach-volume --volume-id "$v" >/dev/null && aws ec2 wait volume-available --volume-ids "$v"
        aws ec2 delete-volume --volume-id "$v" && echo "Lemez törölve: $n ($v)"
    done
    for s in $(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$n" --query 'Snapshots[].SnapshotId' --output text); do aws ec2 delete-snapshot --snapshot-id "$s" && echo "Pillanatkép törölve: $s"; done
done
# [ADATBAZIS_TORLES] Adatbázis, végső mentés nélkül
for n in $ADATBAZIS_TORLES; do aws rds delete-db-instance --db-instance-identifier "$n" --skip-final-snapshot --delete-automated-backups >/dev/null && echo "Törlöm, 5-10 perc: $n" && aws rds wait db-instance-deleted --db-instance-identifier "$n"; done
# [DB_KEP_TORLES] Az adatbázis kézi pillanatképei
for n in $DB_KEP_TORLES; do
    for s in $(aws rds describe-db-snapshots --db-instance-identifier "$n" --snapshot-type manual --query 'DBSnapshots[].DBSnapshotIdentifier' --output text); do aws rds delete-db-snapshot --db-snapshot-identifier "$s" >/dev/null && echo "Pillanatkép törölve: $s"; done
done
# [TAROLO_TORLES] Tároló, minden fájllal és régi verzióval
for n in $TAROLO_TORLES; do
    b="$n-$(aws sts get-caller-identity --query Account --output text)"; aws s3 rm "s3://$b" --recursive --quiet
    for w in Versions DeleteMarkers; do
        aws s3api list-object-versions --bucket "$b" --query "$w[].[Key,VersionId]" --output text 2>/dev/null | while IFS=$'\t' read -r k v; do [ -n "$v" ] && [ "$k" != None ] && aws s3api delete-object --bucket "$b" --key "$k" --version-id "$v" >/dev/null; done
    done
    aws s3api delete-bucket --bucket "$b" && echo "Tároló törölve: $b"
done
# [FUGGVENY_TORLES] Függvény és időzítése
for n in $FUGGVENY_TORLES; do
    aws events remove-targets --rule "$n-idozites" --ids 1 >/dev/null 2>&1; aws events delete-rule --name "$n-idozites" >/dev/null 2>&1
    aws lambda delete-function --function-name "$n" >/dev/null && echo "Függvény törölve: $n"
done
# [HALOZAT_TORLES] A saját hálózat minden része, a legbelsőtől kifelé
if [ -n "$HALOZAT_TORLES" ]; then
    V=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$HALOZAT_TORLES-vpc" --query 'Vpcs[0].VpcId' --output text); F="Name=vpc-id,Values=$V"
    for x in $(aws ec2 describe-nat-gateways --filter "$F" Name=state,Values=available --query 'NatGateways[].NatGatewayId' --output text); do aws ec2 delete-nat-gateway --nat-gateway-id "$x" >/dev/null; aws ec2 wait nat-gateway-deleted --nat-gateway-ids "$x"; done
    for x in $(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$HALOZAT_TORLES-nat-ip" --query 'Addresses[].AllocationId' --output text); do aws ec2 release-address --allocation-id "$x"; done
    aws rds delete-db-subnet-group --db-subnet-group-name "$HALOZAT_TORLES-db" 2>/dev/null
    for k in $(seq 60); do [ "$(aws ec2 describe-network-interfaces --filters "$F" --query 'length(NetworkInterfaces)' --output text)" = 0 ] && break; sleep 10; done
    for x in $(aws ec2 describe-route-tables --filters "$F" --query 'RouteTables[].Associations[?!Main].RouteTableAssociationId[]' --output text); do aws ec2 disassociate-route-table --association-id "$x"; done
    for x in $(aws ec2 describe-subnets --filters "$F" --query 'Subnets[].SubnetId' --output text); do aws ec2 delete-subnet --subnet-id "$x"; done
    for x in $(aws ec2 describe-route-tables --filters "$F" "Name=tag:Projekt,Values=$HALOZAT_TORLES" --query 'RouteTables[].RouteTableId' --output text); do aws ec2 delete-route-table --route-table-id "$x"; done
    for x in $(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$V" --query 'InternetGateways[].InternetGatewayId' --output text); do aws ec2 detach-internet-gateway --internet-gateway-id "$x" --vpc-id "$V"; aws ec2 delete-internet-gateway --internet-gateway-id "$x"; done
    for k in 1 2; do for x in $(aws ec2 describe-security-groups --filters "$F" --query "SecurityGroups[?GroupName!='default'].GroupId" --output text); do aws ec2 delete-security-group --group-id "$x" >/dev/null 2>&1; done; done
    aws ec2 delete-vpc --vpc-id "$V" && echo "Hálózat törölve: $HALOZAT_TORLES-vpc"
fi
# [-] Ellenőrzés: ami még fut vagy pénzbe kerül
echo '== ELLENŐRZÉS: AMI MÉG MEGVAN =='
aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Allapot:State.Name}" --output table
aws ec2 describe-volumes --query "Volumes[].{Lemez:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State}" --output table
aws ec2 describe-addresses --query 'Addresses[].{FixCim:PublicIp,Gep:InstanceId}' --output table
aws ec2 describe-nat-gateways --filter Name=state,Values=available,pending --query 'NatGateways[].{NAT:NatGatewayId,Allapot:State}' --output table
aws elbv2 describe-load-balancers --query 'LoadBalancers[].{Eloszto:LoadBalancerName,Allapot:State.Code}' --output table
aws rds describe-db-instances --query 'DBInstances[].{Adatbazis:DBInstanceIdentifier,Allapot:DBInstanceStatus}' --output table
aws rds describe-db-snapshots --snapshot-type manual --query 'DBSnapshots[].{AdatbazisKep:DBSnapshotIdentifier,Allapot:Status}' --output table
aws s3 ls
PROBAVEGE
trap vege EXIT
fut 02_halozat 'proba-vpc' 'proba-belso2' 'igw-'
fut 02_ujra 'proba-vpc' 'proba-nyilvanos2'
fut 03_tuzfal '10.0.0.0/16' 'Bezárva: 22' 'icmp'
fut 04_gep_amazon 'Amazon Linux' 'Szia!' 'Belépés: ssh'
fut 04_gep_ubuntu 'Ubuntu' 'Belépés: ssh'
fut 04_ujra 'Már van proba1' 'Szia!'
fut 03_gepre 'ELLENŐRZÉS'
fut 05_lemez 'in-use' '/adat' 'completed'
fut 05_noveles '5 GB -> 8 GB' '7.8G'
fut 05_kepbol 'Pillanatképből' '/adat2'
fut 06_tarolo 'Enabled' 'Total Objects' 'Szia!' 'X-Amz-Signature'
fut 06_tomorit 'tar.gz'
fut 09_figyeles 'proba1-cpu' 'proba1-tetlen'
fut 10_fuggveny 'Szia, most' 'ENABLED'
fut 10_ujra 'sajat'
fut 12_tavoli 'Mem:' 'eredmenyek'
fut 12_ssm 'Mem:'
fut 01_adatok 'proba1' 'proba-adat' 'szk-proba' 'proba-sg' 'adatok.txt'
fut 13_leallit 'Leállítva: proba3'
fut 13_indit 'Elindítva: proba3'
fi
if [ $RESZ = 2 ]; then
cat > 02_nat.sh <<'PROBAVEGE'
#!/bin/bash
# 02_halozat.sh - AWS: saját hálózat (VPC): alhálózatok, internetkijárat, útvonalak. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
PROJEKT='proba'                       # minden neve ezzel kezdődik: vizsga-vpc, vizsga-nyilvanos1…
HALO='10.0.0.0/16'                    # a teljes hálózat címtartománya
NYILVANOS1='10.0.1.0/24'              # nyilvános alhálózat: innen és ide van internet
NYILVANOS2='10.0.2.0/24'             # ha második nyilvános is kell, másik zónában (terheléselosztóhoz kötelező)
BELSO1='10.0.11.0/24'                # ha belső alhálózat is kell: kívülről nem érhető el
BELSO2='10.0.12.0/24'                # ha második belső is kell, másik zónában (RDS-hez kötelező)
NAT='igen'                           # ha a belső gépek kiléphessenek az internetre (NAT gateway, óránként pénzbe kerül!)
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni; címkék: ezekről ismeri fel később, mi a miénk
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
cimke(){ echo "ResourceType=$1,Tags=[{Key=Name,Value=$PROJEKT-$2},{Key=Projekt,Value=$PROJEKT}]"; }
# [-] A hálózat (VPC); ha már van ilyen nevű, azt használja
VPC=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$PROJEKT-vpc" --query 'Vpcs[0].VpcId' --output text)
if [ "$VPC" = None ]; then
    VPC=$(aws ec2 create-vpc --cidr-block "$HALO" --tag-specifications "$(cimke vpc vpc)" --query Vpc.VpcId --output text)
    aws ec2 wait vpc-available --vpc-ids "$VPC"
fi
aws ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-hostnames
# [-] Internetkijárat (internet gateway)
IGW=$(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC" --query 'InternetGateways[0].InternetGatewayId' --output text)
if [ "$IGW" = None ]; then
    IGW=$(aws ec2 create-internet-gateway --tag-specifications "$(cimke internet-gateway igw)" --query InternetGateway.InternetGatewayId --output text)
    aws ec2 attach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$VPC"
fi
# [-] Útvonaltáblák: a nyilvános az internetkijáratra mutat
utvonal(){
    local R; R=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC" "Name=tag:Name,Values=$PROJEKT-$1" --query 'RouteTables[0].RouteTableId' --output text)
    [ "$R" = None ] && R=$(aws ec2 create-route-table --vpc-id "$VPC" --tag-specifications "$(cimke route-table "$1")" --query RouteTable.RouteTableId --output text)
    echo "$R"
}
UT_NY=$(utvonal ut-nyilvanos)
aws ec2 create-route --route-table-id "$UT_NY" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW" >/dev/null 2>&1
# [-] Alhálózatok: név, cím, hányadik zóna, útvonaltábla
ZONA=($(aws ec2 describe-availability-zones --filters Name=state,Values=available --query 'sort(AvailabilityZones[].ZoneName)' --output text))
alhalo(){
    local S; S=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "Name=tag:Name,Values=$PROJEKT-$1" --query 'Subnets[0].SubnetId' --output text)
    [ "$S" = None ] && S=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block "$2" --availability-zone "${ZONA[$3]}" --tag-specifications "$(cimke subnet "$1")" --query Subnet.SubnetId --output text)
    aws ec2 associate-route-table --route-table-id "$4" --subnet-id "$S" >/dev/null 2>&1
    echo "$S"
}
NY1=$(alhalo nyilvanos1 "$NYILVANOS1" 0 "$UT_NY")
aws ec2 modify-subnet-attribute --subnet-id "$NY1" --map-public-ip-on-launch
# [NYILVANOS2] Második nyilvános alhálózat, másik zónában
[ -n "$NYILVANOS2" ] && NY2=$(alhalo nyilvanos2 "$NYILVANOS2" 1 "$UT_NY") && aws ec2 modify-subnet-attribute --subnet-id "$NY2" --map-public-ip-on-launch
[ -n "$BELSO1$BELSO2" ] && UT_B=$(utvonal ut-belso)
# [BELSO1] Belső alhálózat
[ -n "$BELSO1" ] && alhalo belso1 "$BELSO1" 0 "$UT_B" >/dev/null
# [BELSO2] Második belső alhálózat, másik zónában
[ -n "$BELSO2" ] && alhalo belso2 "$BELSO2" 1 "$UT_B" >/dev/null
# [NAT] NAT gateway a nyilvános alhálózatban, a belső útvonaltábla erre mutat
if [ -n "$NAT" ]; then
    N=$(aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$VPC" Name=state,Values=available,pending --query 'NatGateways[0].NatGatewayId' --output text)
    if [ "$N" = None ]; then
        IP=$(aws ec2 allocate-address --domain vpc --tag-specifications "$(cimke elastic-ip nat-ip)" --query AllocationId --output text)
        N=$(aws ec2 create-nat-gateway --subnet-id "$NY1" --allocation-id "$IP" --tag-specifications "$(cimke natgateway nat)" --query NatGateway.NatGatewayId --output text)
    fi
    aws ec2 wait nat-gateway-available --nat-gateway-ids "$N"
    aws ec2 create-route --route-table-id "$(utvonal ut-belso)" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$N" >/dev/null 2>&1
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-vpcs --vpc-ids "$VPC" --query "Vpcs[].{Nev:Tags[?Key=='Name']|[0].Value,VPC:VpcId,Cim:CidrBlock,Allapot:State}" --output table
aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" --query "sort_by(Subnets,&CidrBlock)[].{Nev:Tags[?Key=='Name']|[0].Value,Alhalozat:SubnetId,Cim:CidrBlock,Zona:AvailabilityZone,Nyilvanos:MapPublicIpOnLaunch}" --output table
aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC" "Name=tag:Projekt,Values=$PROJEKT" --query "RouteTables[].Routes[].{Hova:DestinationCidrBlock,Internet:GatewayId,NAT:NatGatewayId}" --output table
PROBAVEGE
cat > 08_terheles.sh <<'PROBAVEGE'
#!/bin/bash
# 08_terheles.sh - AWS: terheléselosztó (ALB) és automatikus skálázás: több webszerver egy cím mögött. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba'                           # minden neve ezzel kezdődik: bolt-lb, bolt-asg…
OLDAL='<h1>Webbolt</h1>'              # a kezdőlap; alá minden gép kiírja a saját nevét
TIPUS='t3.micro'                      # a gépek mérete
MIN='2'                               # ennyi gép mindig fusson (ha egy kiesik, magától pótolja)
MAX='4'                               # legfeljebb ennyi lehet
PROJEKT='proba'                       # ha a 2. blokk saját hálózatába kell (ott a NYILVANOS2 is legyen bekapcsolva)
CEL_CPU='50'                         # ha a gépek száma a terhelést kövesse - cél CPU %
#SZEREPKOR='LabInstanceProfile'       # ha a gépeknek IAM-szerepkör is kell
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
VSZ='Name=isDefault,Values=true'; ASZ='Name=default-for-az,Values=true'
# [PROJEKT] A saját hálózat két nyilvános alhálózata
[ -n "$PROJEKT" ] && VSZ="Name=tag:Name,Values=$PROJEKT-vpc" && ASZ="Name=tag:Name,Values=$PROJEKT-nyilvanos1,$PROJEKT-nyilvanos2"
VPC=$(aws ec2 describe-vpcs --filters "$VSZ" --query 'Vpcs[0].VpcId' --output text)
ALH=($(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "$ASZ" --query 'sort_by(Subnets,&AvailabilityZone)[0:2].SubnetId' --output text))
[ ${#ALH[@]} -lt 2 ] && { echo 'KÉT NYILVÁNOS ALHÁLÓZAT KELL, KÉT ZÓNÁBAN (2. blokk: NYILVANOS2)'; exit 1; }
# [-] Két tűzfal: a világ csak az elosztót éri el, a gépeket csak az elosztó
csoport(){
    local S; S=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$1" --query 'SecurityGroups[0].GroupId' --output text)
    [ "$S" = None ] && S=$(aws ec2 create-security-group --group-name "$1" --description "$1" --vpc-id "$VPC" --query GroupId --output text)
    echo "$S"
}
SG_LB=$(csoport "$NEV-lb-sg"); SG_GEP=$(csoport "$NEV-gep-sg")
aws ec2 authorize-security-group-ingress --group-id "$SG_LB" --protocol tcp --port 80 --cidr 0.0.0.0/0 >/dev/null 2>&1
aws ec2 authorize-security-group-ingress --group-id "$SG_GEP" --protocol tcp --port 80 --source-group "$SG_LB" >/dev/null 2>&1
# [-] Indítósablon: ilyen gépeket hoz létre, webszerverrel
AMI=$(aws ssm get-parameters --names /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query 'Parameters[0].Value' --output text 2>/dev/null)
[ "${AMI:-None}" = None ] && AMI=$(aws ec2 describe-images --owners amazon --filters 'Name=name,Values=al2023-ami-2023.*-x86_64' Name=state,Values=available --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
UD=$(base64 -w0 <<VEGE2
#!/bin/bash
dnf -y install httpd
echo '<meta charset="utf-8">$OLDAL<p>'"\$(hostname)</p>" > /var/www/html/index.html
systemctl enable --now httpd
VEGE2
)
PROFIL=''
# [SZEREPKOR] IAM-szerepkör
[ -n "$SZEREPKOR" ] && PROFIL="\"IamInstanceProfile\":{\"Name\":\"$SZEREPKOR\"},"
SABLON="{$PROFIL\"ImageId\":\"$AMI\",\"InstanceType\":\"$TIPUS\",\"UserData\":\"$UD\",\"NetworkInterfaces\":[{\"DeviceIndex\":0,\"AssociatePublicIpAddress\":true,\"Groups\":[\"$SG_GEP\"]}],\"TagSpecifications\":[{\"ResourceType\":\"instance\",\"Tags\":[{\"Key\":\"Name\",\"Value\":\"$NEV-gep\"}]}]}"
if aws ec2 describe-launch-templates --launch-template-names "$NEV-sablon" >/dev/null 2>&1; then
    aws ec2 create-launch-template-version --launch-template-name "$NEV-sablon" --launch-template-data "$SABLON" >/dev/null
else aws ec2 create-launch-template --launch-template-name "$NEV-sablon" --launch-template-data "$SABLON" >/dev/null; fi
# [-] Terheléselosztó, célcsoport (kik a gépek), figyelő (80-as port)
TG=$(aws elbv2 describe-target-groups --names "$NEV-tg" --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null)
[ -z "$TG" ] && TG=$(aws elbv2 create-target-group --name "$NEV-tg" --protocol HTTP --port 80 --vpc-id "$VPC" --health-check-path / --query 'TargetGroups[0].TargetGroupArn' --output text)
LB=$(aws elbv2 describe-load-balancers --names "$NEV-lb" --query 'LoadBalancers[0].LoadBalancerArn' --output text 2>/dev/null)
if [ -z "$LB" ]; then
    LB=$(aws elbv2 create-load-balancer --name "$NEV-lb" --subnets "${ALH[@]}" --security-groups "$SG_LB" --query 'LoadBalancers[0].LoadBalancerArn' --output text)
    aws elbv2 create-listener --load-balancer-arn "$LB" --protocol HTTP --port 80 --default-actions "Type=forward,TargetGroupArn=$TG" >/dev/null
fi
# [-] Automatikus skálázás: mindig legalább MIN, legfeljebb MAX gép
if [ "$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$NEV-asg" --query 'length(AutoScalingGroups)' --output text)" = 0 ]; then
    aws autoscaling create-auto-scaling-group --auto-scaling-group-name "$NEV-asg" --launch-template "LaunchTemplateName=$NEV-sablon,Version=\$Latest" --min-size "$MIN" --max-size "$MAX" --desired-capacity "$MIN" \
        --vpc-zone-identifier "${ALH[0]},${ALH[1]}" --target-group-arns "$TG" --health-check-type ELB --health-check-grace-period 180
else aws autoscaling update-auto-scaling-group --auto-scaling-group-name "$NEV-asg" --min-size "$MIN" --max-size "$MAX"; fi
# [CEL_CPU] A terheléshez igazodva
[ -n "$CEL_CPU" ] && aws autoscaling put-scaling-policy --auto-scaling-group-name "$NEV-asg" --policy-name cpu --policy-type TargetTrackingScaling \
    --target-tracking-configuration "{\"PredefinedMetricSpecification\":{\"PredefinedMetricType\":\"ASGAverageCPUUtilization\"},\"TargetValue\":$CEL_CPU}" >/dev/null
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
CIM=$(aws elbv2 describe-load-balancers --load-balancer-arns "$LB" --query 'LoadBalancers[0].DNSName' --output text)
echo 'Várok az elosztóra és a gépekre (3-5 perc)…'; aws elbv2 wait load-balancer-available --load-balancer-arns "$LB"
for k in $(seq 40); do [ "$(aws elbv2 describe-target-health --target-group-arn "$TG" --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" --output text)" -ge "$MIN" ] && break; sleep 10; done
aws elbv2 describe-target-health --target-group-arn "$TG" --query 'TargetHealthDescriptions[].{Gep:Target.Id,Allapot:TargetHealth.State}' --output table
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$NEV-asg" --query 'AutoScalingGroups[].{Nev:AutoScalingGroupName,Min:MinSize,Kert:DesiredCapacity,Max:MaxSize}' --output table
echo "Böngészőben: http://$CIM"
for k in 1 2 3 4; do curl -s -m 5 "http://$CIM"; done
PROBAVEGE
cat > 07_adatbazis.sh <<'PROBAVEGE'
#!/bin/bash
# 07_adatbazis.sh - AWS: kezelt adatbázis (RDS): létrehozás, elérés, betöltés, pillanatkép. Újra is futtatható. A létrehozás 5-10 perc.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba-db'                        # az adatbázis-szerver neve
MOTOR='mysql'                         # mysql · mariadb · postgres
FELHASZNALO='dbadmin'                 # a rendszergazda neve
JELSZO='Password123'                  # a jelszava (legalább 8 karakter)
ADATBAZIS='bolt'                      # ezt az üres adatbázist létrehozza benne
#MERET='db.t3.small'                  # ha a db.t3.micro kevés
#PROJEKT='vizsga'                     # ha a 2. blokk hálózatának két belső alhálózatába kell (ott a BELSO1 és a BELSO2 is legyen bekapcsolva)
#CSAK_INNEN='web1-sg'                 # ha csak egy gépcsoport érheti el - a security group neve
NYILVANOS='igen'                     # ha az internetről, a CloudShellből is el kell érni
BETOLT='bolt.sql'                     # ha egy .sql fájlt be kell tölteni (mysql, mariadb; a NYILVANOS is kell) - fájl
PILLANATKEP='igen'                   # ha pillanatkép (mentés) is kell
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
PORT=3306; [ "$MOTOR" = postgres ] && PORT=5432
VSZ='Name=isDefault,Values=true'; OPC=()
# [PROJEKT] A saját hálózat két belső alhálózata
if [ -n "$PROJEKT" ]; then
    VSZ="Name=tag:Name,Values=$PROJEKT-vpc"
    ALH=$(aws ec2 describe-subnets --filters "Name=tag:Name,Values=$PROJEKT-belso1,$PROJEKT-belso2" --query 'Subnets[].SubnetId' --output text)
    aws rds describe-db-subnet-groups --db-subnet-group-name "$PROJEKT-db" >/dev/null 2>&1 ||
        aws rds create-db-subnet-group --db-subnet-group-name "$PROJEKT-db" --db-subnet-group-description "$PROJEKT" --subnet-ids $ALH >/dev/null
    OPC+=(--db-subnet-group-name "$PROJEKT-db")
fi
VPC=$(aws ec2 describe-vpcs --filters "$VSZ" --query 'Vpcs[0].VpcId' --output text)
csoport(){ aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$1" --query 'SecurityGroups[0].GroupId' --output text; }
# [-] Tűzfal: csak az adatbázis portja, alapból a hálózaton belülről
SG=$(csoport "$NEV-sg")
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$NEV-sg" --description "$NEV" --vpc-id "$VPC" --query GroupId --output text)
HONNAN=(--cidr "$(aws ec2 describe-vpcs --vpc-ids "$VPC" --query 'Vpcs[0].CidrBlock' --output text)")
# [CSAK_INNEN] Csak egy gépcsoportból
[ -n "$CSAK_INNEN" ] && HONNAN=(--source-group "$(csoport "$CSAK_INNEN")")
aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port $PORT "${HONNAN[@]}" >/dev/null 2>&1
# [NYILVANOS] Az internetről is
NY=--no-publicly-accessible
[ -n "$NYILVANOS" ] && NY=--publicly-accessible && aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port $PORT --cidr 0.0.0.0/0 >/dev/null 2>&1
# [-] Az adatbázis-szerver; ha már van, marad
if ! aws rds describe-db-instances --db-instance-identifier "$NEV" >/dev/null 2>&1; then
    aws rds create-db-instance --db-instance-identifier "$NEV" --engine "$MOTOR" --db-instance-class "${MERET:-db.t3.micro}" --allocated-storage 20 --storage-type gp2 \
        --master-username "$FELHASZNALO" --master-user-password "$JELSZO" --db-name "$ADATBAZIS" --vpc-security-group-ids "$SG" --backup-retention-period 1 --no-multi-az $NY "${OPC[@]}" >/dev/null || exit 1
fi
echo 'Várok, míg elkészül (5-10 perc)…'; aws rds wait db-instance-available --db-instance-identifier "$NEV"
CIM=$(aws rds describe-db-instances --db-instance-identifier "$NEV" --query 'DBInstances[0].Endpoint.Address' --output text)
# [BETOLT] Az .sql fájl betöltése
if [ -n "$BETOLT" ]; then
    command -v mysql >/dev/null || sudo dnf -y -q install mariadb1011-client-utils || sudo dnf -y -q install mariadb105
    MYSQL_PWD="$JELSZO" mysql -h "$CIM" -u "$FELHASZNALO" --default-character-set=utf8mb4 "$ADATBAZIS" < "$BETOLT" && MYSQL_PWD="$JELSZO" mysql -h "$CIM" -u "$FELHASZNALO" -t "$ADATBAZIS" -e 'SHOW TABLES;'
fi
# [PILLANATKEP] Pillanatkép dátummal
if [ -n "$PILLANATKEP" ]; then
    K="$NEV-$(date +%Y%m%d-%H%M)"; aws rds create-db-snapshot --db-instance-identifier "$NEV" --db-snapshot-identifier "$K" >/dev/null
    aws rds wait db-snapshot-available --db-snapshot-identifier "$K"
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws rds describe-db-instances --db-instance-identifier "$NEV" --query 'DBInstances[].{Nev:DBInstanceIdentifier,Motor:Engine,Meret:DBInstanceClass,GB:AllocatedStorage,Allapot:DBInstanceStatus,Nyilvanos:PubliclyAccessible}' --output table
echo "Cím: $CIM   port: $PORT   felhasználó: $FELHASZNALO   adatbázis: $ADATBAZIS"
[ "$MOTOR" = postgres ] && echo "Belépés: psql -h $CIM -U $FELHASZNALO $ADATBAZIS" || echo "Belépés: mysql -h $CIM -u $FELHASZNALO -p$JELSZO $ADATBAZIS"
# [PILLANATKEP] A pillanatképek
[ -n "$PILLANATKEP" ] && aws rds describe-db-snapshots --db-instance-identifier "$NEV" --query 'DBSnapshots[].{Nev:DBSnapshotIdentifier,Fajta:SnapshotType,Allapot:Status}' --output table
PROBAVEGE
cat > 07_belso.sh <<'PROBAVEGE'
#!/bin/bash
# 07_adatbazis.sh - AWS: kezelt adatbázis (RDS): létrehozás, elérés, betöltés, pillanatkép. Újra is futtatható. A létrehozás 5-10 perc.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba-db2'                       # az adatbázis-szerver neve
MOTOR='mysql'                         # mysql · mariadb · postgres
FELHASZNALO='dbadmin'                 # a rendszergazda neve
JELSZO='Password123'                  # a jelszava (legalább 8 karakter)
ADATBAZIS='bolt'                      # ezt az üres adatbázist létrehozza benne
#MERET='db.t3.small'                  # ha a db.t3.micro kevés
PROJEKT='proba'                       # ha a 2. blokk hálózatának két belső alhálózatába kell (ott a BELSO1 és a BELSO2 is legyen bekapcsolva)
CSAK_INNEN='proba-gep-sg'             # ha csak egy gépcsoport érheti el - a security group neve
#NYILVANOS='igen'                     # ha az internetről, a CloudShellből is el kell érni
#BETOLT='bolt.sql'                    # ha egy .sql fájlt be kell tölteni (mysql, mariadb; a NYILVANOS is kell) - fájl
#PILLANATKEP='igen'                   # ha pillanatkép (mentés) is kell
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
PORT=3306; [ "$MOTOR" = postgres ] && PORT=5432
VSZ='Name=isDefault,Values=true'; OPC=()
# [PROJEKT] A saját hálózat két belső alhálózata
if [ -n "$PROJEKT" ]; then
    VSZ="Name=tag:Name,Values=$PROJEKT-vpc"
    ALH=$(aws ec2 describe-subnets --filters "Name=tag:Name,Values=$PROJEKT-belso1,$PROJEKT-belso2" --query 'Subnets[].SubnetId' --output text)
    aws rds describe-db-subnet-groups --db-subnet-group-name "$PROJEKT-db" >/dev/null 2>&1 ||
        aws rds create-db-subnet-group --db-subnet-group-name "$PROJEKT-db" --db-subnet-group-description "$PROJEKT" --subnet-ids $ALH >/dev/null
    OPC+=(--db-subnet-group-name "$PROJEKT-db")
fi
VPC=$(aws ec2 describe-vpcs --filters "$VSZ" --query 'Vpcs[0].VpcId' --output text)
csoport(){ aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$1" --query 'SecurityGroups[0].GroupId' --output text; }
# [-] Tűzfal: csak az adatbázis portja, alapból a hálózaton belülről
SG=$(csoport "$NEV-sg")
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$NEV-sg" --description "$NEV" --vpc-id "$VPC" --query GroupId --output text)
HONNAN=(--cidr "$(aws ec2 describe-vpcs --vpc-ids "$VPC" --query 'Vpcs[0].CidrBlock' --output text)")
# [CSAK_INNEN] Csak egy gépcsoportból
[ -n "$CSAK_INNEN" ] && HONNAN=(--source-group "$(csoport "$CSAK_INNEN")")
aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port $PORT "${HONNAN[@]}" >/dev/null 2>&1
# [NYILVANOS] Az internetről is
NY=--no-publicly-accessible
[ -n "$NYILVANOS" ] && NY=--publicly-accessible && aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port $PORT --cidr 0.0.0.0/0 >/dev/null 2>&1
# [-] Az adatbázis-szerver; ha már van, marad
if ! aws rds describe-db-instances --db-instance-identifier "$NEV" >/dev/null 2>&1; then
    aws rds create-db-instance --db-instance-identifier "$NEV" --engine "$MOTOR" --db-instance-class "${MERET:-db.t3.micro}" --allocated-storage 20 --storage-type gp2 \
        --master-username "$FELHASZNALO" --master-user-password "$JELSZO" --db-name "$ADATBAZIS" --vpc-security-group-ids "$SG" --backup-retention-period 1 --no-multi-az $NY "${OPC[@]}" >/dev/null || exit 1
fi
echo 'Várok, míg elkészül (5-10 perc)…'; aws rds wait db-instance-available --db-instance-identifier "$NEV"
CIM=$(aws rds describe-db-instances --db-instance-identifier "$NEV" --query 'DBInstances[0].Endpoint.Address' --output text)
# [BETOLT] Az .sql fájl betöltése
if [ -n "$BETOLT" ]; then
    command -v mysql >/dev/null || sudo dnf -y -q install mariadb1011-client-utils || sudo dnf -y -q install mariadb105
    MYSQL_PWD="$JELSZO" mysql -h "$CIM" -u "$FELHASZNALO" --default-character-set=utf8mb4 "$ADATBAZIS" < "$BETOLT" && MYSQL_PWD="$JELSZO" mysql -h "$CIM" -u "$FELHASZNALO" -t "$ADATBAZIS" -e 'SHOW TABLES;'
fi
# [PILLANATKEP] Pillanatkép dátummal
if [ -n "$PILLANATKEP" ]; then
    K="$NEV-$(date +%Y%m%d-%H%M)"; aws rds create-db-snapshot --db-instance-identifier "$NEV" --db-snapshot-identifier "$K" >/dev/null
    aws rds wait db-snapshot-available --db-snapshot-identifier "$K"
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws rds describe-db-instances --db-instance-identifier "$NEV" --query 'DBInstances[].{Nev:DBInstanceIdentifier,Motor:Engine,Meret:DBInstanceClass,GB:AllocatedStorage,Allapot:DBInstanceStatus,Nyilvanos:PubliclyAccessible}' --output table
echo "Cím: $CIM   port: $PORT   felhasználó: $FELHASZNALO   adatbázis: $ADATBAZIS"
[ "$MOTOR" = postgres ] && echo "Belépés: psql -h $CIM -U $FELHASZNALO $ADATBAZIS" || echo "Belépés: mysql -h $CIM -u $FELHASZNALO -p$JELSZO $ADATBAZIS"
# [PILLANATKEP] A pillanatképek
[ -n "$PILLANATKEP" ] && aws rds describe-db-snapshots --db-instance-identifier "$NEV" --query 'DBSnapshots[].{Nev:DBSnapshotIdentifier,Fajta:SnapshotType,Allapot:Status}' --output table
PROBAVEGE
cat > 01_adatok.sh <<'PROBAVEGE'
#!/bin/bash
# 01_adatok.sh - AWS: a felhőben lévő dolgok fő adatai. Semmit nem változtat, bármikor futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEPEK='igen'                         # ha a virtuális gépek kellenek: név, típus, állapot, címek
#TERHELES='igen'                      # ha a gépek processzorterhelése is kell (az elmúlt óra átlaga)
#LEMEZEK='igen'                       # ha a lemezek kellenek: méret, melyik géphez tartozik
HALOZAT='igen'                       # ha a hálózat kell: VPC-k és alhálózatok
TUZFAL='igen'                        # ha a nyitott portok kellenek (security groupok)
#TAROLOK='igen'                       # ha az S3-tárolók kellenek: fájlok száma, méret
ADATBAZISOK='igen'                   # ha az RDS-adatbázisok kellenek
#FELHASZNALOK='igen'                  # ha az IAM-felhasználók kellenek
#CSV='gepek.csv'                      # ha a gépek listája CSV-fájlba is kell - fájlnév
#TOMORIT='adatok.tar.gz'              # ha az eredmény tömörítve is kell - fájlnév
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gyujt(){
echo "== FIÓK, RÉGIÓ ($(date '+%Y-%m-%d %H:%M')) =="
aws sts get-caller-identity --query '{Fiok:Account,Ki:Arn}' --output table
echo "Régió: $REGIO"
# [GEPEK] Virtuális gépek (EC2)
if [ -n "$GEPEK" ]; then
    echo '== VIRTUÁLIS GÉPEK =='
    aws ec2 describe-instances --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Tipus:InstanceType,Allapot:State.Name,Kulso:PublicIpAddress,Belso:PrivateIpAddress,Zona:Placement.AvailabilityZone}" --output table
fi
# [TERHELES] Processzor az elmúlt órában
if [ -n "$TERHELES" ]; then
    echo '== PROCESSZOR, AZ ELMÚLT ÓRA ÁTLAGA =='
    for i in $(aws ec2 describe-instances --filters Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text); do
        c=$(aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$i" --start-time "$(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ)" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 3600 --statistics Average --query 'Datapoints[0].Average' --output text)
        echo "$i  $c %"
    done
fi
# [LEMEZEK] Lemezek (EBS)
if [ -n "$LEMEZEK" ]; then
    echo '== LEMEZEK =='
    aws ec2 describe-volumes --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Tipus:VolumeType,Allapot:State,Gep:Attachments[0].InstanceId}" --output table
fi
# [HALOZAT] Hálózatok (VPC) és alhálózatok
if [ -n "$HALOZAT" ]; then
    echo '== HÁLÓZATOK =='
    aws ec2 describe-vpcs --query "Vpcs[].{Nev:Tags[?Key=='Name']|[0].Value,VPC:VpcId,Cim:CidrBlock,Alap:IsDefault}" --output table
    aws ec2 describe-subnets --query "Subnets[].{Nev:Tags[?Key=='Name']|[0].Value,Alhalozat:SubnetId,VPC:VpcId,Cim:CidrBlock,Zona:AvailabilityZone,Nyilvanos:MapPublicIpOnLaunch}" --output table
fi
# [TUZFAL] Nyitott portok csoportonként
if [ -n "$TUZFAL" ]; then
    echo '== NYITOTT PORTOK =='
    aws ec2 describe-security-groups --query 'SecurityGroups[].[GroupId,GroupName]' --output text | while read -r i n; do
        echo "-- $n ($i)"
        aws ec2 describe-security-groups --group-ids "$i" --query "SecurityGroups[0].IpPermissions[].{Protokoll:IpProtocol,Tol:FromPort,Ig:ToPort,Honnan:join(', ', [IpRanges[].CidrIp, UserIdGroupPairs[].GroupId][])}" --output table
    done
fi
# [TAROLOK] Tárolók (S3)
if [ -n "$TAROLOK" ]; then
    echo '== S3-TÁROLÓK =='
    for b in $(aws s3api list-buckets --query 'Buckets[].Name' --output text); do
        [ "$b" = None ] && continue
        echo "$b $(aws s3 ls "s3://$b" --recursive --summarize --human-readable | tail -2 | tr -s ' \n' ' ')"
    done
fi
# [ADATBAZISOK] Adatbázisok (RDS)
if [ -n "$ADATBAZISOK" ]; then
    echo '== ADATBÁZISOK =='
    aws rds describe-db-instances --query 'DBInstances[].{Nev:DBInstanceIdentifier,Motor:Engine,Meret:DBInstanceClass,GB:AllocatedStorage,Allapot:DBInstanceStatus,Cim:Endpoint.Address}' --output table
fi
# [FELHASZNALOK] Felhasználók (IAM)
if [ -n "$FELHASZNALOK" ]; then
    echo '== FELHASZNÁLÓK =='
    aws iam list-users --query 'Users[].{Nev:UserName,Letrehozva:CreateDate}' --output table
fi
# [-] Mindez a képernyőre és fájlba is
}
gyujt 2>&1 | tee adatok.txt
# [CSV] A gépek listája CSV-be
if [ -n "$CSV" ]; then
    echo 'Nev;Azonosito;Tipus;Allapot;KulsoIP;BelsoIP' > "$CSV"
    aws ec2 describe-instances --query "Reservations[].Instances[].[Tags[?Key=='Name']|[0].Value,InstanceId,InstanceType,State.Name,PublicIpAddress,PrivateIpAddress]" --output text | tr '\t' ';' >> "$CSV"
    cat "$CSV"
fi
# [TOMORIT] Az eredmény tömörítve
[ -n "$TOMORIT" ] && tar -czf "$TOMORIT" adatok.txt $CSV && tar -tzf "$TOMORIT"
# [-] A kész fájlok
ls -lh adatok.txt $CSV $TOMORIT
PROBAVEGE
cat > 99_takaritas.sh <<'PROBAVEGE'
#!/bin/bash
# 13_torles.sh - AWS: leállítás, indítás, törlés. Alapból csak megmutatja, mi fut; csak azt törli, amit bekapcsolsz.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
#LEALLIT='web1'                       # ha gépet kell leállítani (a lemeze megmarad) - nevek szóközzel
#INDIT='web1'                         # ha leállított gépet kell elindítani - nevek szóközzel
#GEP_TORLES='web1 web2'               # ha gépet kell véglegesen törölni, a fix címével együtt - nevek szóközzel
#LEMEZ_TORLES='adat'                  # ha lemezt és a pillanatképeit kell törölni - nevek szóközzel
TERHELES_TORLES='proba'               # ha a 8. blokk elosztóját és gépeit kell törölni - a neve
ADATBAZIS_TORLES='proba-db proba-db2' # ha RDS-adatbázist kell törölni - a neve
DB_KEP_TORLES='proba-db'              # ha az adatbázis kézzel készített pillanatképei sem kellenek - az adatbázis neve
#TAROLO_TORLES='szk-vizsga'           # ha S3-tárolót kell törölni, minden fájljával - a neve (fiókszám nélkül)
#FUGGVENY_TORLES='udvozlo'            # ha Lambda-függvényt kell törölni - a neve
HALOZAT_TORLES='proba'                # ha a 2. blokk hálózatát kell törölni (előbb a benne lévő gépeket!) - a PROJEKT neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gep(){ aws ec2 describe-instances --filters "Name=tag:Name,Values=$1" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text; }
# [LEALLIT] Leállítás
for n in $LEALLIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 stop-instances --instance-ids $i >/dev/null && aws ec2 wait instance-stopped --instance-ids $i && echo "Leállítva: $n"; done
# [INDIT] Indítás
for n in $INDIT; do i=$(gep "$n"); [ -n "$i" ] && aws ec2 start-instances --instance-ids $i >/dev/null && aws ec2 wait instance-running --instance-ids $i && echo "Elindítva: $n"; done
# [TERHELES_TORLES] Skálázás, elosztó, célcsoport, sablon (ebben a sorrendben)
if [ -n "$TERHELES_TORLES" ]; then
    t=$TERHELES_TORLES
    aws autoscaling delete-auto-scaling-group --auto-scaling-group-name "$t-asg" --force-delete
    for k in $(seq 60); do [ "$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$t-asg" --query 'length(AutoScalingGroups)' --output text)" = 0 ] && break; sleep 10; done
    L=$(aws elbv2 describe-load-balancers --names "$t-lb" --query 'LoadBalancers[0].LoadBalancerArn' --output text 2>/dev/null)
    [ -n "$L" ] && aws elbv2 delete-load-balancer --load-balancer-arn "$L" && aws elbv2 wait load-balancers-deleted --load-balancer-arns "$L"
    G=$(aws elbv2 describe-target-groups --names "$t-tg" --query 'TargetGroups[0].TargetGroupArn' --output text 2>/dev/null)
    [ -n "$G" ] && for k in $(seq 12); do aws elbv2 delete-target-group --target-group-arn "$G" >/dev/null 2>&1 && break; sleep 10; done      # az elosztó törlése után még pár másodpercig foglalt
    aws ec2 delete-launch-template --launch-template-name "$t-sablon" >/dev/null; echo "Törölve: $t (elosztó, skálázás)"
fi
# [GEP_TORLES] Gépek törlése, fix címmel
for n in $GEP_TORLES; do
    i=$(gep "$n"); [ -n "$i" ] && aws ec2 terminate-instances --instance-ids $i >/dev/null && aws ec2 wait instance-terminated --instance-ids $i && echo "Törölve: $n"
    a=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
    [ "$a" != None ] && aws ec2 release-address --allocation-id "$a" && echo "Fix cím elengedve: $n"
done
# [LEMEZ_TORLES] Lemezek és pillanatképek
for n in $LEMEZ_TORLES; do
    for v in $(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$n" --query 'Volumes[].VolumeId' --output text); do
        [ "$(aws ec2 describe-volumes --volume-ids "$v" --query 'Volumes[0].State' --output text)" = in-use ] && aws ec2 detach-volume --volume-id "$v" >/dev/null && aws ec2 wait volume-available --volume-ids "$v"
        aws ec2 delete-volume --volume-id "$v" && echo "Lemez törölve: $n ($v)"
    done
    for s in $(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$n" --query 'Snapshots[].SnapshotId' --output text); do aws ec2 delete-snapshot --snapshot-id "$s" && echo "Pillanatkép törölve: $s"; done
done
# [ADATBAZIS_TORLES] Adatbázis, végső mentés nélkül
for n in $ADATBAZIS_TORLES; do aws rds delete-db-instance --db-instance-identifier "$n" --skip-final-snapshot --delete-automated-backups >/dev/null && echo "Törlöm, 5-10 perc: $n" && aws rds wait db-instance-deleted --db-instance-identifier "$n"; done
# [DB_KEP_TORLES] Az adatbázis kézi pillanatképei
for n in $DB_KEP_TORLES; do
    for s in $(aws rds describe-db-snapshots --db-instance-identifier "$n" --snapshot-type manual --query 'DBSnapshots[].DBSnapshotIdentifier' --output text); do aws rds delete-db-snapshot --db-snapshot-identifier "$s" >/dev/null && echo "Pillanatkép törölve: $s"; done
done
# [TAROLO_TORLES] Tároló, minden fájllal és régi verzióval
for n in $TAROLO_TORLES; do
    b="$n-$(aws sts get-caller-identity --query Account --output text)"; aws s3 rm "s3://$b" --recursive --quiet
    for w in Versions DeleteMarkers; do
        aws s3api list-object-versions --bucket "$b" --query "$w[].[Key,VersionId]" --output text 2>/dev/null | while IFS=$'\t' read -r k v; do [ -n "$v" ] && [ "$k" != None ] && aws s3api delete-object --bucket "$b" --key "$k" --version-id "$v" >/dev/null; done
    done
    aws s3api delete-bucket --bucket "$b" && echo "Tároló törölve: $b"
done
# [FUGGVENY_TORLES] Függvény és időzítése
for n in $FUGGVENY_TORLES; do
    aws events remove-targets --rule "$n-idozites" --ids 1 >/dev/null 2>&1; aws events delete-rule --name "$n-idozites" >/dev/null 2>&1
    aws lambda delete-function --function-name "$n" >/dev/null && echo "Függvény törölve: $n"
done
# [HALOZAT_TORLES] A saját hálózat minden része, a legbelsőtől kifelé
if [ -n "$HALOZAT_TORLES" ]; then
    V=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$HALOZAT_TORLES-vpc" --query 'Vpcs[0].VpcId' --output text); F="Name=vpc-id,Values=$V"
    for x in $(aws ec2 describe-nat-gateways --filter "$F" Name=state,Values=available --query 'NatGateways[].NatGatewayId' --output text); do aws ec2 delete-nat-gateway --nat-gateway-id "$x" >/dev/null; aws ec2 wait nat-gateway-deleted --nat-gateway-ids "$x"; done
    for x in $(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$HALOZAT_TORLES-nat-ip" --query 'Addresses[].AllocationId' --output text); do aws ec2 release-address --allocation-id "$x"; done
    aws rds delete-db-subnet-group --db-subnet-group-name "$HALOZAT_TORLES-db" 2>/dev/null
    for k in $(seq 60); do [ "$(aws ec2 describe-network-interfaces --filters "$F" --query 'length(NetworkInterfaces)' --output text)" = 0 ] && break; sleep 10; done
    for x in $(aws ec2 describe-route-tables --filters "$F" --query 'RouteTables[].Associations[?!Main].RouteTableAssociationId[]' --output text); do aws ec2 disassociate-route-table --association-id "$x"; done
    for x in $(aws ec2 describe-subnets --filters "$F" --query 'Subnets[].SubnetId' --output text); do aws ec2 delete-subnet --subnet-id "$x"; done
    for x in $(aws ec2 describe-route-tables --filters "$F" "Name=tag:Projekt,Values=$HALOZAT_TORLES" --query 'RouteTables[].RouteTableId' --output text); do aws ec2 delete-route-table --route-table-id "$x"; done
    for x in $(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$V" --query 'InternetGateways[].InternetGatewayId' --output text); do aws ec2 detach-internet-gateway --internet-gateway-id "$x" --vpc-id "$V"; aws ec2 delete-internet-gateway --internet-gateway-id "$x"; done
    for k in 1 2; do for x in $(aws ec2 describe-security-groups --filters "$F" --query "SecurityGroups[?GroupName!='default'].GroupId" --output text); do aws ec2 delete-security-group --group-id "$x" >/dev/null 2>&1; done; done
    aws ec2 delete-vpc --vpc-id "$V" && echo "Hálózat törölve: $HALOZAT_TORLES-vpc"
fi
# [-] Ellenőrzés: ami még fut vagy pénzbe kerül
echo '== ELLENŐRZÉS: AMI MÉG MEGVAN =='
aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Allapot:State.Name}" --output table
aws ec2 describe-volumes --query "Volumes[].{Lemez:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State}" --output table
aws ec2 describe-addresses --query 'Addresses[].{FixCim:PublicIp,Gep:InstanceId}' --output table
aws ec2 describe-nat-gateways --filter Name=state,Values=available,pending --query 'NatGateways[].{NAT:NatGatewayId,Allapot:State}' --output table
aws elbv2 describe-load-balancers --query 'LoadBalancers[].{Eloszto:LoadBalancerName,Allapot:State.Code}' --output table
aws rds describe-db-instances --query 'DBInstances[].{Adatbazis:DBInstanceIdentifier,Allapot:DBInstanceStatus}' --output table
aws rds describe-db-snapshots --snapshot-type manual --query 'DBSnapshots[].{AdatbazisKep:DBSnapshotIdentifier,Allapot:Status}' --output table
aws s3 ls
PROBAVEGE
trap vege EXIT
fut 02_nat 'nat-'
fut 08_terheles 'healthy' 'Webbolt'
fut 07_adatbazis 'available' 'Tables_in_bolt' 'proba-db-'
fut 07_belso 'available'
fut 01_adatok 'proba-db' 'proba-gep'
fi
if [ $RESZ = 3 ]; then
cat > 04_gep.sh <<'PROBAVEGE'
#!/bin/bash
# 04_gep.sh - AWS: virtuális gép (EC2): kulcs, tűzfal, gép, webszerver, fix cím. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='proba1'                          # a gép neve; több egyforma gép szóközzel: 'web1 web2'
RENDSZER='amazon'                     # amazon · ubuntu · windows
TIPUS='t3.micro'                      # a gép mérete (Windowshoz: t3.medium)
PORTOK='22 80'                        # bárhonnan elérhető portok (Windowshoz: 3389)
WEB='<h1>Szia!</h1>'                  # webszerver is kell rá, ezzel a kezdőlappal
# ===== PARANCSOK =====
# A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# Kulcs a belépéshez: ~/vizsga-kulcs.pem
if [ ! -s ~/vizsga-kulcs.pem ]; then
    aws ec2 delete-key-pair --key-name vizsga-kulcs >/dev/null 2>&1
    (umask 077; aws ec2 create-key-pair --key-name vizsga-kulcs --query KeyMaterial --output text > ~/vizsga-kulcs.pem)
fi
# A rendszer legfrissebb képe (AMI) és a belépő felhasználó neve
  U='/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64'; FH=ec2-user; KI=amazon; MINTA='al2023-ami-2023.*-x86_64'
for u in $U; do
    AMI=$(aws ssm get-parameters --names "$u" --query 'Parameters[0].Value' --output text 2>/dev/null)
    [ "${AMI:-None}" != None ] && break
done
[ "${AMI:-None}" = None ] && AMI=$(aws ec2 describe-images --owners "$KI" --filters "Name=name,Values=$MINTA" Name=state,Values=available --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
echo "Rendszerkép: $AMI"
# Hálózat: az alap, vagy a saját
VSZ='Name=isDefault,Values=true'; ASZ='Name=default-for-az,Values=true'; NYILV=true
VPC=$(aws ec2 describe-vpcs --filters "$VSZ" --query 'Vpcs[0].VpcId' --output text)
ALH=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "$ASZ" --query 'sort_by(Subnets,&AvailabilityZone)[0].SubnetId' --output text)
[ "$ALH" = None ] && { echo "NINCS ILYEN HÁLÓZAT VAGY ALHÁLÓZAT ($VSZ, $ASZ)"; exit 1; }
# Tűzfal (security group) a megadott portokkal
SGN="${NEV%% *}-sg"
SG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=$SGN" --query 'SecurityGroups[0].GroupId' --output text)
[ "$SG" = None ] && SG=$(aws ec2 create-security-group --group-name "$SGN" --description "$SGN" --vpc-id "$VPC" --query GroupId --output text)
for p in $PORTOK; do aws ec2 authorize-security-group-ingress --group-id "$SG" --protocol tcp --port "$p" --cidr 0.0.0.0/0 >/dev/null 2>&1; done
OPC=()
# Webszerver: ez a szkript a gép első indulásakor fut le (user data)
cat > indulo.txt <<VEGE2
#!/bin/bash
if command -v dnf; then dnf -y install httpd; systemctl enable --now httpd
else export DEBIAN_FRONTEND=noninteractive; apt-get update; apt-get -y install apache2; fi
echo '<meta charset="utf-8">$WEB<p>'"\$(hostname)</p>" > /var/www/html/index.html
VEGE2
OPC+=(--user-data file://indulo.txt)
# A gépek létrehozása; ami már van, azt elindítja
GEPEK=''
for n in $NEV; do
    I=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$n" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[0].Instances[0].InstanceId' --output text)
    if [ "$I" != None ]; then
        echo "Már van $n ($I), elindítom"
        [ "$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].State.Name' --output text)" = stopping ] && aws ec2 wait instance-stopped --instance-ids "$I"
        aws ec2 start-instances --instance-ids "$I" >/dev/null
    else
        I=$(aws ec2 run-instances --image-id "$AMI" --instance-type "$TIPUS" --key-name vizsga-kulcs "${OPC[@]}" \
            --network-interfaces "DeviceIndex=0,SubnetId=$ALH,Groups=$SG,AssociatePublicIpAddress=$NYILV" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$n},{Key=Belepes,Value=$FH}]" --query 'Instances[0].InstanceId' --output text)
    fi
    [ -z "$I" ] && { echo "NEM JÖTT LÉTRE: $n (a hiba fent)"; continue; }
    aws ec2 wait instance-running --instance-ids "$I"; GEPEK="$GEPEK $I"
done
# Ellenőrzés
echo '== ELLENŐRZÉS =='
[ -z "$GEPEK" ] && exit 1
aws ec2 describe-instances --instance-ids $GEPEK --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Tipus:InstanceType,Allapot:State.Name,Kulso:PublicIpAddress,Belso:PrivateIpAddress}" --output table
for i in $GEPEK; do
    IP=$(aws ec2 describe-instances --instance-ids "$i" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
    [ "$IP" = None ] && { echo "$i: nincs nyilvános címe, csak a hálózaton belülről érhető el"; continue; }
    if [[ " $PORTOK " == *' 22 '* ]]; then
        for k in $(seq 24); do ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 "$FH@$IP" 'hostname; . /etc/os-release; echo "$PRETTY_NAME"; free -h | head -2; df -h /' && break; sleep 5; done
        echo "Belépés: ssh -i ~/vizsga-kulcs.pem $FH@$IP"
    fi
    # A weboldal: telepítés után 1-2 percig is tarthat
    for k in $(seq 40); do curl -sf -m 5 "http://$IP" && break; sleep 5; done
    echo "Böngészőben: http://$IP"
done
PROBAVEGE
cat > 05_lemez.sh <<'PROBAVEGE'
#!/bin/bash
# 05_lemez.sh - AWS: lemez (EBS) egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='proba1'                          # melyik géphez - a gép neve
LEMEZ='proba-adat'                    # a lemez neve; ha még nincs, létrehozza
MERET_GB='5'                          # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
MAPPA='/adat'                         # a gépen belül is használatba kell venni: formázás, csatolás - mappa
PILLANATKEP='igen'                    # pillanatkép (snapshot) is kell róla
# ===== PARANCSOK =====
# A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# A gép és a zónája (a lemeznek ugyanabban a zónában kell lennie)
read -r I ZONA IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,Placement.AvailabilityZone,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
[ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $GEP"; exit 1; }
# A lemez: ha már van, azt használja
V=$(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$LEMEZ" "Name=availability-zone,Values=$ZONA" --query 'Volumes[0].VolumeId' --output text)
if [ "$V" = None ]; then
    OPC=(--size "$MERET_GB")
    V=$(aws ec2 create-volume "${OPC[@]}" --availability-zone "$ZONA" --volume-type gp3 --tag-specifications "ResourceType=volume,Tags=[{Key=Name,Value=$LEMEZ}]" --query VolumeId --output text)
    aws ec2 wait volume-available --volume-ids "$V"
fi
# Növelés, ha a kért méret nagyobb
MOST=$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].Size' --output text)
if [ "$MERET_GB" -gt "$MOST" ]; then
    aws ec2 modify-volume --volume-id "$V" --size "$MERET_GB" >/dev/null && echo "Növelés: $MOST GB -> $MERET_GB GB"
    for k in $(seq 60); do
        a=$(aws ec2 describe-volumes-modifications --volume-ids "$V" --query 'VolumesModifications[0].ModificationState' --output text)
        case $a in optimizing|completed) break;; esac; sleep 5
    done
fi
# Csatolás az első szabad eszköznévre
if [ "$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].State' --output text)" = available ]; then
    FOGLALT=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].BlockDeviceMappings[].DeviceName' --output text)
    for b in f g h i j k l m n o p; do [[ $FOGLALT == */dev/sd$b* ]] || break; done
    aws ec2 attach-volume --volume-id "$V" --instance-id "$I" --device "/dev/sd$b" >/dev/null
    aws ec2 wait volume-in-use --volume-ids "$V"
fi
# A gépen belül: formázás (csak ha üres), csatolás, fstab, a fájlrendszer megnövelése
ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${FH/None/ec2-user}@$IP" 'sudo bash -s' <<VEGE2
D=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${V/-/}
for i in \$(seq 30); do [ -e \$D ] && break; sleep 2; done
blkid \$D >/dev/null || mkfs.ext4 -q -L "$LEMEZ" \$D
# pillanatképből készült lemez: ugyanaz az azonosítója (UUID), mint az eredetinek - ha az is ezen a gépen van, kap egy újat
U=\$(blkid -c /dev/null -s UUID -o value \$D)
if [ \$(blkid -c /dev/null -t UUID="\$U" -o device | wc -l) -gt 1 ] && ! findmnt -n "\$(readlink -f \$D)" >/dev/null; then
    e2fsck -fy \$D >/dev/null 2>&1; tune2fs -U random -L "$LEMEZ" \$D >/dev/null
    U=\$(blkid -c /dev/null -s UUID -o value \$D)
fi
mkdir -p "$MAPPA"
grep -q "\$U" /etc/fstab || echo "UUID=\$U $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload; mount -a; resize2fs \$D 2>/dev/null
df -h "$MAPPA"; ls -la "$MAPPA"
VEGE2
# Pillanatkép dátummal
S=$(aws ec2 create-snapshot --volume-id "$V" --description "$LEMEZ $(date +%Y-%m-%d_%H%M)" --tag-specifications "ResourceType=snapshot,Tags=[{Key=Name,Value=$LEMEZ-$(date +%Y%m%d-%H%M)},{Key=Lemez,Value=$LEMEZ}]" --query SnapshotId --output text)
echo "Pillanatkép: $S (várok, míg elkészül)"; aws ec2 wait snapshot-completed --snapshot-ids "$S"
# Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$I" --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State,Eszkoz:Attachments[0].Device}" --output table
aws ec2 describe-snapshots --owner-ids self --query "sort_by(Snapshots,&StartTime)[].{Azonosito:SnapshotId,Lemez:Tags[?Key=='Lemez']|[0].Value,GB:VolumeSize,Mikor:StartTime,Allapot:State}" --output table
PROBAVEGE
cat > 05_kepbol.sh <<'PROBAVEGE'
#!/bin/bash
# 05_lemez.sh - AWS: lemez (EBS) egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='proba1'                          # melyik géphez - a gép neve
LEMEZ='proba-adat2'                   # a lemez neve; ha még nincs, létrehozza
MERET_GB='6'                          # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
KEPBOL='proba-adat'                   # az új lemez egy másik lemez legutóbbi pillanatképéből készüljön - annak a lemeznek a neve
MAPPA='/adat2'                        # a gépen belül is használatba kell venni: formázás, csatolás - mappa
# ===== PARANCSOK =====
# A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# A gép és a zónája (a lemeznek ugyanabban a zónában kell lennie)
read -r I ZONA IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,Placement.AvailabilityZone,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
[ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $GEP"; exit 1; }
# A lemez: ha már van, azt használja
V=$(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$LEMEZ" "Name=availability-zone,Values=$ZONA" --query 'Volumes[0].VolumeId' --output text)
if [ "$V" = None ]; then
    OPC=(--size "$MERET_GB")
    # A legutóbbi pillanatképből
    S=$(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$KEPBOL" Name=status,Values=completed --query 'sort_by(Snapshots,&StartTime)[-1].SnapshotId' --output text)
    [ "$S" = None ] && { echo "NINCS PILLANATKÉP: $KEPBOL"; exit 1; }
    OPC+=(--snapshot-id "$S"); echo "Pillanatképből: $S"
    V=$(aws ec2 create-volume "${OPC[@]}" --availability-zone "$ZONA" --volume-type gp3 --tag-specifications "ResourceType=volume,Tags=[{Key=Name,Value=$LEMEZ}]" --query VolumeId --output text)
    aws ec2 wait volume-available --volume-ids "$V"
fi
# Növelés, ha a kért méret nagyobb
MOST=$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].Size' --output text)
if [ "$MERET_GB" -gt "$MOST" ]; then
    aws ec2 modify-volume --volume-id "$V" --size "$MERET_GB" >/dev/null && echo "Növelés: $MOST GB -> $MERET_GB GB"
    for k in $(seq 60); do
        a=$(aws ec2 describe-volumes-modifications --volume-ids "$V" --query 'VolumesModifications[0].ModificationState' --output text)
        case $a in optimizing|completed) break;; esac; sleep 5
    done
fi
# Csatolás az első szabad eszköznévre
if [ "$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].State' --output text)" = available ]; then
    FOGLALT=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].BlockDeviceMappings[].DeviceName' --output text)
    for b in f g h i j k l m n o p; do [[ $FOGLALT == */dev/sd$b* ]] || break; done
    aws ec2 attach-volume --volume-id "$V" --instance-id "$I" --device "/dev/sd$b" >/dev/null
    aws ec2 wait volume-in-use --volume-ids "$V"
fi
# A gépen belül: formázás (csak ha üres), csatolás, fstab, a fájlrendszer megnövelése
ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${FH/None/ec2-user}@$IP" 'sudo bash -s' <<VEGE2
D=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${V/-/}
for i in \$(seq 30); do [ -e \$D ] && break; sleep 2; done
blkid \$D >/dev/null || mkfs.ext4 -q -L "$LEMEZ" \$D
# pillanatképből készült lemez: ugyanaz az azonosítója (UUID), mint az eredetinek - ha az is ezen a gépen van, kap egy újat
U=\$(blkid -c /dev/null -s UUID -o value \$D)
if [ \$(blkid -c /dev/null -t UUID="\$U" -o device | wc -l) -gt 1 ] && ! findmnt -n "\$(readlink -f \$D)" >/dev/null; then
    e2fsck -fy \$D >/dev/null 2>&1; tune2fs -U random -L "$LEMEZ" \$D >/dev/null
    U=\$(blkid -c /dev/null -s UUID -o value \$D)
fi
mkdir -p "$MAPPA"
grep -q "\$U" /etc/fstab || echo "UUID=\$U $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload; mount -a; resize2fs \$D 2>/dev/null
df -h "$MAPPA"; ls -la "$MAPPA"
VEGE2
# Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$I" --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State,Eszkoz:Attachments[0].Device}" --output table
aws ec2 describe-snapshots --owner-ids self --query "sort_by(Snapshots,&StartTime)[].{Azonosito:SnapshotId,Lemez:Tags[?Key=='Lemez']|[0].Value,GB:VolumeSize,Mikor:StartTime,Allapot:State}" --output table
PROBAVEGE
cat > 05_ujra.sh <<'PROBAVEGE'
#!/bin/bash
# 05_lemez.sh - AWS: lemez (EBS) egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='proba1'                          # melyik géphez - a gép neve
LEMEZ='proba-adat2'                   # a lemez neve; ha még nincs, létrehozza
MERET_GB='6'                          # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
KEPBOL='proba-adat'                   # az új lemez egy másik lemez legutóbbi pillanatképéből készüljön - annak a lemeznek a neve
MAPPA='/adat2'                        # a gépen belül is használatba kell venni: formázás, csatolás - mappa
# ===== PARANCSOK =====
# A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# A gép és a zónája (a lemeznek ugyanabban a zónában kell lennie)
read -r I ZONA IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,Placement.AvailabilityZone,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
[ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $GEP"; exit 1; }
# A lemez: ha már van, azt használja
V=$(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$LEMEZ" "Name=availability-zone,Values=$ZONA" --query 'Volumes[0].VolumeId' --output text)
if [ "$V" = None ]; then
    OPC=(--size "$MERET_GB")
    # A legutóbbi pillanatképből
    S=$(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$KEPBOL" Name=status,Values=completed --query 'sort_by(Snapshots,&StartTime)[-1].SnapshotId' --output text)
    [ "$S" = None ] && { echo "NINCS PILLANATKÉP: $KEPBOL"; exit 1; }
    OPC+=(--snapshot-id "$S"); echo "Pillanatképből: $S"
    V=$(aws ec2 create-volume "${OPC[@]}" --availability-zone "$ZONA" --volume-type gp3 --tag-specifications "ResourceType=volume,Tags=[{Key=Name,Value=$LEMEZ}]" --query VolumeId --output text)
    aws ec2 wait volume-available --volume-ids "$V"
fi
# Növelés, ha a kért méret nagyobb
MOST=$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].Size' --output text)
if [ "$MERET_GB" -gt "$MOST" ]; then
    aws ec2 modify-volume --volume-id "$V" --size "$MERET_GB" >/dev/null && echo "Növelés: $MOST GB -> $MERET_GB GB"
    for k in $(seq 60); do
        a=$(aws ec2 describe-volumes-modifications --volume-ids "$V" --query 'VolumesModifications[0].ModificationState' --output text)
        case $a in optimizing|completed) break;; esac; sleep 5
    done
fi
# Csatolás az első szabad eszköznévre
if [ "$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].State' --output text)" = available ]; then
    FOGLALT=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].BlockDeviceMappings[].DeviceName' --output text)
    for b in f g h i j k l m n o p; do [[ $FOGLALT == */dev/sd$b* ]] || break; done
    aws ec2 attach-volume --volume-id "$V" --instance-id "$I" --device "/dev/sd$b" >/dev/null
    aws ec2 wait volume-in-use --volume-ids "$V"
fi
# A gépen belül: formázás (csak ha üres), csatolás, fstab, a fájlrendszer megnövelése
ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${FH/None/ec2-user}@$IP" 'sudo bash -s' <<VEGE2
D=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${V/-/}
for i in \$(seq 30); do [ -e \$D ] && break; sleep 2; done
blkid \$D >/dev/null || mkfs.ext4 -q -L "$LEMEZ" \$D
# pillanatképből készült lemez: ugyanaz az azonosítója (UUID), mint az eredetinek - ha az is ezen a gépen van, kap egy újat
U=\$(blkid -c /dev/null -s UUID -o value \$D)
if [ \$(blkid -c /dev/null -t UUID="\$U" -o device | wc -l) -gt 1 ] && ! findmnt -n "\$(readlink -f \$D)" >/dev/null; then
    e2fsck -fy \$D >/dev/null 2>&1; tune2fs -U random -L "$LEMEZ" \$D >/dev/null
    U=\$(blkid -c /dev/null -s UUID -o value \$D)
fi
mkdir -p "$MAPPA"
grep -q "\$U" /etc/fstab || echo "UUID=\$U $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload; mount -a; resize2fs \$D 2>/dev/null
df -h "$MAPPA"; ls -la "$MAPPA"
VEGE2
# Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$I" --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State,Eszkoz:Attachments[0].Device}" --output table
aws ec2 describe-snapshots --owner-ids self --query "sort_by(Snapshots,&StartTime)[].{Azonosito:SnapshotId,Lemez:Tags[?Key=='Lemez']|[0].Value,GB:VolumeSize,Mikor:StartTime,Allapot:State}" --output table
PROBAVEGE
cat > 12_tavoli.sh <<'PROBAVEGE'
#!/bin/bash
# 12_tavoli.sh - AWS: parancs vagy saját szkript futtatása a felhőben lévő gépeken, az eredmény fájlba. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEPEK='proba1'                        # melyik gépeken - nevek szóközzel
PARANCS='hostname; uptime; free -h; df -h /; ip -br a' # mit futtasson rajtuk (rootként)
# ===== PARANCSOK =====
# A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
KI="eredmeny_$(date +%Y-%m-%d_%H%M)"; mkdir -p "$KI"
printf '#!/bin/bash\n%s\n' "$PARANCS" > "$KI/futtat.sh"
# Gépenként: a cím lekérdezése, belépés, futtatás, az eredmény fájlba
for g in $GEPEK; do
    read -r I IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$g" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
    [ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $g"; continue; }
    echo "=== $g ($I)"
    ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10 "${FH/None/ec2-user}@$IP" 'sudo bash -s' < "$KI/futtat.sh" 2>&1 | tee "$KI/$g.txt"
done
# Ellenőrzés
echo '== ELLENŐRZÉS =='
ls -lh "$KI"
PROBAVEGE
cat > 01_adatok.sh <<'PROBAVEGE'
#!/bin/bash
# 01_adatok.sh - AWS: a felhőben lévő dolgok fő adatai. Semmit nem változtat, bármikor futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEPEK='igen'                          # a virtuális gépek kellenek: név, típus, állapot, címek
TERHELES='igen'                       # a gépek processzorterhelése is kell (az elmúlt óra átlaga)
LEMEZEK='igen'                        # a lemezek kellenek: méret, melyik géphez tartozik
HALOZAT='igen'                        # a hálózat kell: VPC-k és alhálózatok
TUZFAL='igen'                         # a nyitott portok kellenek (security groupok)
TAROLOK='igen'                        # az S3-tárolók kellenek: fájlok száma, méret
ADATBAZISOK='igen'                    # az RDS-adatbázisok kellenek
FELHASZNALOK='igen'                   # az IAM-felhasználók kellenek
CSV='gepek.csv'                       # a gépek listája CSV-fájlba is kell - fájlnév
TOMORIT='adatok.tar.gz'               # az eredmény tömörítve is kell - fájlnév
# ===== PARANCSOK =====
# A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gyujt(){
echo "== FIÓK, RÉGIÓ ($(date '+%Y-%m-%d %H:%M')) =="
aws sts get-caller-identity --query '{Fiok:Account,Ki:Arn}' --output table
echo "Régió: $REGIO"
# Virtuális gépek (EC2)
echo '== VIRTUÁLIS GÉPEK =='
aws ec2 describe-instances --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Tipus:InstanceType,Allapot:State.Name,Kulso:PublicIpAddress,Belso:PrivateIpAddress,Zona:Placement.AvailabilityZone}" --output table
# Processzor az elmúlt órában
echo '== PROCESSZOR, AZ ELMÚLT ÓRA ÁTLAGA =='
for i in $(aws ec2 describe-instances --filters Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text); do
    c=$(aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name CPUUtilization --dimensions "Name=InstanceId,Value=$i" --start-time "$(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ)" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --period 3600 --statistics Average --query 'Datapoints[0].Average' --output text)
    echo "$i  $c %"
done
# Lemezek (EBS)
echo '== LEMEZEK =='
aws ec2 describe-volumes --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Tipus:VolumeType,Allapot:State,Gep:Attachments[0].InstanceId}" --output table
# Hálózatok (VPC) és alhálózatok
echo '== HÁLÓZATOK =='
aws ec2 describe-vpcs --query "Vpcs[].{Nev:Tags[?Key=='Name']|[0].Value,VPC:VpcId,Cim:CidrBlock,Alap:IsDefault}" --output table
aws ec2 describe-subnets --query "Subnets[].{Nev:Tags[?Key=='Name']|[0].Value,Alhalozat:SubnetId,VPC:VpcId,Cim:CidrBlock,Zona:AvailabilityZone,Nyilvanos:MapPublicIpOnLaunch}" --output table
# Nyitott portok csoportonként
echo '== NYITOTT PORTOK =='
aws ec2 describe-security-groups --query 'SecurityGroups[].[GroupId,GroupName]' --output text | while read -r i n; do
    echo "-- $n ($i)"
    aws ec2 describe-security-groups --group-ids "$i" --query "SecurityGroups[0].IpPermissions[].{Protokoll:IpProtocol,Tol:FromPort,Ig:ToPort,Honnan:join(', ', [IpRanges[].CidrIp, UserIdGroupPairs[].GroupId][])}" --output table
done
# Tárolók (S3)
echo '== S3-TÁROLÓK =='
for b in $(aws s3api list-buckets --query 'Buckets[].Name' --output text); do
    [ "$b" = None ] && continue
    echo "$b $(aws s3 ls "s3://$b" --recursive --summarize --human-readable | tail -2 | tr -s ' \n' ' ')"
done
# Adatbázisok (RDS)
echo '== ADATBÁZISOK =='
aws rds describe-db-instances --query 'DBInstances[].{Nev:DBInstanceIdentifier,Motor:Engine,Meret:DBInstanceClass,GB:AllocatedStorage,Allapot:DBInstanceStatus,Cim:Endpoint.Address}' --output table
# Felhasználók (IAM)
echo '== FELHASZNÁLÓK =='
aws iam list-users --query 'Users[].{Nev:UserName,Letrehozva:CreateDate}' --output table
# Mindez a képernyőre és fájlba is
}
gyujt 2>&1 | tee adatok.txt
# A gépek listája CSV-be
echo 'Nev;Azonosito;Tipus;Allapot;KulsoIP;BelsoIP' > "$CSV"
aws ec2 describe-instances --query "Reservations[].Instances[].[Tags[?Key=='Name']|[0].Value,InstanceId,InstanceType,State.Name,PublicIpAddress,PrivateIpAddress]" --output text | tr '\t' ';' >> "$CSV"
cat "$CSV"
# Az eredmény tömörítve
tar -czf "$TOMORIT" adatok.txt $CSV && tar -tzf "$TOMORIT"
# A kész fájlok
ls -lh adatok.txt $CSV $TOMORIT
PROBAVEGE
cat > 99_takaritas.sh <<'PROBAVEGE'
#!/bin/bash
# 13_torles.sh - AWS: leállítás, indítás, törlés. Alapból csak megmutatja, mi fut; csak azt törli, amit bekapcsolsz.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP_TORLES='proba1'                   # gépet kell véglegesen törölni, a fix címével együtt - nevek szóközzel
LEMEZ_TORLES='proba-adat proba-adat2' # ha lemezt és a pillanatképeit kell törölni - nevek szóközzel
DB_KEP_TORLES='proba-db'              # az adatbázis kézzel készített pillanatképei sem kellenek - az adatbázis neve
# ===== PARANCSOK =====
# A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
gep(){ aws ec2 describe-instances --filters "Name=tag:Name,Values=$1" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text; }
# Gépek törlése, fix címmel
for n in $GEP_TORLES; do
    i=$(gep "$n"); [ -n "$i" ] && aws ec2 terminate-instances --instance-ids $i >/dev/null && aws ec2 wait instance-terminated --instance-ids $i && echo "Törölve: $n"
    a=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$n-ip" --query 'Addresses[0].AllocationId' --output text)
    [ "$a" != None ] && aws ec2 release-address --allocation-id "$a" && echo "Fix cím elengedve: $n"
done
# Lemezek és pillanatképek
for n in $LEMEZ_TORLES; do
    for v in $(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$n" --query 'Volumes[].VolumeId' --output text); do
        [ "$(aws ec2 describe-volumes --volume-ids "$v" --query 'Volumes[0].State' --output text)" = in-use ] && aws ec2 detach-volume --volume-id "$v" >/dev/null && aws ec2 wait volume-available --volume-ids "$v"
        aws ec2 delete-volume --volume-id "$v" && echo "Lemez törölve: $n ($v)"
    done
    for s in $(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$n" --query 'Snapshots[].SnapshotId' --output text); do aws ec2 delete-snapshot --snapshot-id "$s" && echo "Pillanatkép törölve: $s"; done
done
# Az adatbázis kézi pillanatképei
for n in $DB_KEP_TORLES; do
    for s in $(aws rds describe-db-snapshots --db-instance-identifier "$n" --snapshot-type manual --query 'DBSnapshots[].DBSnapshotIdentifier' --output text); do aws rds delete-db-snapshot --db-snapshot-identifier "$s" >/dev/null && echo "Pillanatkép törölve: $s"; done
done
# Ellenőrzés: ami még fut vagy pénzbe kerül
echo '== ELLENŐRZÉS: AMI MÉG MEGVAN =='
aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:InstanceId,Allapot:State.Name}" --output table
aws ec2 describe-volumes --query "Volumes[].{Lemez:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State}" --output table
aws ec2 describe-addresses --query 'Addresses[].{FixCim:PublicIp,Gep:InstanceId}' --output table
aws ec2 describe-nat-gateways --filter Name=state,Values=available,pending --query 'NatGateways[].{NAT:NatGatewayId,Allapot:State}' --output table
aws elbv2 describe-load-balancers --query 'LoadBalancers[].{Eloszto:LoadBalancerName,Allapot:State.Code}' --output table
aws rds describe-db-instances --query 'DBInstances[].{Adatbazis:DBInstanceIdentifier,Allapot:DBInstanceStatus}' --output table
aws rds describe-db-snapshots --snapshot-type manual --query 'DBSnapshots[].{AdatbazisKep:DBSnapshotIdentifier,Allapot:Status}' --output table
aws s3 ls
PROBAVEGE
trap vege EXIT
fut 04_gep 'Szia!' 'Belépés: ssh'
fut 05_lemez 'in-use' '/adat' 'completed'
fut 05_kepbol 'Pillanatképből' '/adat2'
fut 05_ujra '/adat2'
fut 12_tavoli 'Mem:'
fut 01_adatok 'proba1' 'proba-adat' 'adatok.txt'
fi
