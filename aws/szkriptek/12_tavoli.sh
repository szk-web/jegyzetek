#!/bin/bash
# 12_tavoli.sh - AWS: parancs vagy saját szkript futtatása a felhőben lévő gépeken, az eredmény fájlba. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEPEK='web1'                          # melyik gépeken - nevek szóközzel
PARANCS='hostname; uptime; free -h; df -h /; ip -br a'   # mit futtasson rajtuk (rootként)
#SZKRIPT='23_rendszerinfo.sh'         # ha egy egész szkript fusson - fájl (a Bash-jegyzet bármelyik blokkja jó)
#SSM='igen'                           # ha nincs nyitva a 22-es port: SSH helyett Systems Manager (a gépnek LabInstanceProfile kell)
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
