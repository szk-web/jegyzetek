#!/bin/bash
# 03_tuzfal.sh - AWS: tűzfal (security group): melyik port honnan érhető el. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='web-sg'                          # a csoport neve; ha nincs, létrehozza
PORTOK='22 80 443'                    # bárhonnan elérhető portok (ha nincs ilyen: '')
#PROJEKT='vizsga'                     # ha a 2. blokk saját hálózatába kell (nélküle az alap hálózatba)
#CSAK_INNEN='3306|10.0.0.0/16'        # ha egy port csak egy hálózatból - port|honnan, szóközzel több is
#CSOPORTBOL='5432|web-sg'             # ha egy port csak egy másik csoport gépeiről - port|csoport
#UDP='53'                             # ha UDP-port is kell - portok szóközzel
#PING='igen'                          # ha a gép pingelhető legyen
#LEZAR='22'                           # ha egy bárhonnan nyitott portot be kell zárni - port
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
