#!/bin/bash
# 02_halozat.sh - AWS: saját hálózat (VPC): alhálózatok, internetkijárat, útvonalak. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
PROJEKT='vizsga'                      # minden neve ezzel kezdődik: vizsga-vpc, vizsga-nyilvanos1…
HALO='10.0.0.0/16'                    # a teljes hálózat címtartománya
NYILVANOS1='10.0.1.0/24'              # nyilvános alhálózat: innen és ide van internet
#NYILVANOS2='10.0.2.0/24'             # ha második nyilvános is kell, másik zónában (terheléselosztóhoz kötelező)
#BELSO1='10.0.11.0/24'                # ha belső alhálózat is kell: kívülről nem érhető el
#BELSO2='10.0.12.0/24'                # ha második belső is kell, másik zónában (RDS-hez kötelező)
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
