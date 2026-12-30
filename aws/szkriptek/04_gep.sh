#!/bin/bash
# 04_gep.sh - AWS: virtuális gép (EC2): kulcs, tűzfal, gép, webszerver, fix cím. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='web1'                            # a gép neve; több egyforma gép szóközzel: 'web1 web2'
RENDSZER='amazon'                     # amazon · ubuntu · windows
TIPUS='t3.micro'                      # a gép mérete (Windowshoz: t3.medium)
PORTOK='22 80'                        # bárhonnan elérhető portok (Windowshoz: 3389)
#PROJEKT='vizsga'                     # ha a 2. blokk saját hálózatába kell (nélküle az alap hálózatba)
#ALHALOZAT='nyilvanos2'               # ha nem a nyilvanos1 alhálózatba - nyilvanos2 · belso1 · belso2 (a PROJEKT-tel együtt)
#LEMEZ_GB='20'                        # ha nagyobb rendszerlemez kell - GB
#WEB='<h1>Szia!</h1>'                 # ha webszerver is kell rá, ezzel a kezdőlappal
#INDULO_SZKRIPT='telepit.sh'          # ha az első induláskor a saját szkripted fusson le rajta - fájl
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
