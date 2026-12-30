#!/bin/bash
# 01_adatok.sh - AWS: a felhőben lévő dolgok fő adatai. Semmit nem változtat, bármikor futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
#GEPEK='igen'                         # ha a virtuális gépek kellenek: név, típus, állapot, címek
#TERHELES='igen'                      # ha a gépek processzorterhelése is kell (az elmúlt óra átlaga)
#LEMEZEK='igen'                       # ha a lemezek kellenek: méret, melyik géphez tartozik
#HALOZAT='igen'                       # ha a hálózat kell: VPC-k és alhálózatok
#TUZFAL='igen'                        # ha a nyitott portok kellenek (security groupok)
#TAROLOK='igen'                       # ha az S3-tárolók kellenek: fájlok száma, méret
#ADATBAZISOK='igen'                   # ha az RDS-adatbázisok kellenek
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
