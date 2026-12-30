#!/bin/bash
# 07_adatbazis.sh - AWS: kezelt adatbázis (RDS): létrehozás, elérés, betöltés, pillanatkép. Újra is futtatható. A létrehozás 5-10 perc.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='vizsga-db'                       # az adatbázis-szerver neve
MOTOR='mysql'                         # mysql · mariadb · postgres
FELHASZNALO='dbadmin'                 # a rendszergazda neve
JELSZO='Password123'                  # a jelszava (legalább 8 karakter)
ADATBAZIS='bolt'                      # ezt az üres adatbázist létrehozza benne
#MERET='db.t3.small'                  # ha a db.t3.micro kevés
#PROJEKT='vizsga'                     # ha a 2. blokk hálózatának két belső alhálózatába kell (ott a BELSO1 és a BELSO2 is legyen bekapcsolva)
#CSAK_INNEN='web1-sg'                 # ha csak egy gépcsoport érheti el - a security group neve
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
