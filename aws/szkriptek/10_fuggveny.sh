#!/bin/bash
# 10_fuggveny.sh - AWS: szerver nélküli függvény (Lambda): kód, futtatás, webcím, időzítés. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
NEV='udvozlo'                         # a függvény neve
SZEREPKOR='LabRole'                   # az IAM-szerepkör, amivel fut (Learner Labban: LabRole)
UZENET='Szia'                         # amit a függvény visszaad
#KOD='kod.py'                         # ha saját Python-kód kell - fájl, benne: def handler(event, context):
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
