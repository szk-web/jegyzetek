#!/bin/bash
# 08_terheles.sh - AWS: terheléselosztó (ALB) és automatikus skálázás: több webszerver egy cím mögött. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='bolt'                            # minden neve ezzel kezdődik: bolt-lb, bolt-asg…
OLDAL='<h1>Webbolt</h1>'              # a kezdőlap; alá minden gép kiírja a saját nevét
TIPUS='t3.micro'                      # a gépek mérete
MIN='2'                               # ennyi gép mindig fusson (ha egy kiesik, magától pótolja)
MAX='4'                               # legfeljebb ennyi lehet
#PROJEKT='vizsga'                     # ha a 2. blokk saját hálózatába kell (ott a NYILVANOS2 is legyen bekapcsolva)
#CEL_CPU='50'                         # ha a gépek száma a terhelést kövesse - cél CPU %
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
