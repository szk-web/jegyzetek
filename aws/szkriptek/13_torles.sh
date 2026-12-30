#!/bin/bash
# 13_torles.sh - AWS: leállítás, indítás, törlés. Alapból csak megmutatja, mi fut; csak azt törli, amit bekapcsolsz.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
#LEALLIT='web1'                       # ha gépet kell leállítani (a lemeze megmarad) - nevek szóközzel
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
