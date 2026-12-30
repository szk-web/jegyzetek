#!/bin/bash
# 09_figyeles.sh - AWS: figyelés, riasztás (CloudWatch, SNS). Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='web1'                            # melyik gépet figyelje - a neve
CPU='70'                              # riasszon, ha a processzor ennyi % fölött van 10 percig
#EMAIL='valaki@pelda.hu'              # ha e-mailt is küldjön (a levélben egyszer rá kell kattintani a megerősítésre)
#KIESES='igen'                        # ha azt is jelezze, ha a gép nem válaszol
#LEALLIT='igen'                       # ha a tétlen gépet állítsa le: 1 órán át 2 % alatt (pénzt takarít meg)
#NAPLO='igen'                         # ha a gép processzorának utolsó 3 órája is kell, 5 percenként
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
