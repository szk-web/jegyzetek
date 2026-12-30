#!/bin/bash
# 11_jogok.sh - AWS: jogosultságok (IAM): csoport, felhasználók, jogok, szerepkör. Újra is futtatható. A Learner Lab ezt nem engedi, saját fiókban megy.
# ===== VÁLTOZÓK =====
CSOPORT='fejlesztok'                  # a csoport neve; a jogot a csoport kapja, nem a felhasználó
FELHASZNALOK='kiss.anna nagy.bela'    # a csoport tagjai, szóközzel
JOG='AmazonS3ReadOnlyAccess'          # kész AWS-jog neve: AmazonEC2ReadOnlyAccess · AmazonEC2FullAccess · AmazonS3FullAccess · ReadOnlyAccess · PowerUserAccess
#JELSZO='Titok2026!'                  # ha be is lépnek a webes felületre - első belépéskor cserélniük kell
#KULCS='igen'                         # ha parancssorból is dolgoznak (access key) - egy fájlba kerül
#SAJAT_JOG='s3:GetObject,s3:ListBucket|arn:aws:s3:::szk-*'   # ha csak pontosan megadott dolgokhoz kell jog - műveletek|mire
#SZEREPKOR='web-szerepkor'            # ha egy virtuális gépnek kell jog (kulcs nélkül éri el az AWS-t) - a szerepkör neve
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni (az IAM minden régióban ugyanaz)
export AWS_PAGER='' AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1
jogarn(){ aws iam list-policies --scope AWS --query "Policies[?PolicyName=='$1'].Arn" --output text | xargs; }
JA=$(jogarn "$JOG"); [ -z "$JA" ] && { echo "NINCS ILYEN KÉSZ JOG: $JOG"; exit 1; }
# [-] Csoport és a joga
aws iam get-group --group-name "$CSOPORT" >/dev/null 2>&1 || aws iam create-group --group-name "$CSOPORT" >/dev/null || exit 1
aws iam attach-group-policy --group-name "$CSOPORT" --policy-arn "$JA"
# [SAJAT_JOG] Saját jog a csoportnak
if [ -n "$SAJAT_JOG" ]; then
    M=$(sed 's/,/","/g' <<< "${SAJAT_JOG%%|*}")
    aws iam put-group-policy --group-name "$CSOPORT" --policy-name sajat --policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"$M\"],\"Resource\":\"${SAJAT_JOG#*|}\"}]}"
fi
# [-] Felhasználók a csoportba
for f in $FELHASZNALOK; do
    aws iam get-user --user-name "$f" >/dev/null 2>&1 || aws iam create-user --user-name "$f" >/dev/null
    aws iam add-user-to-group --group-name "$CSOPORT" --user-name "$f"
    # [JELSZO] Webes belépés, kötelező jelszócserével
    if [ -n "$JELSZO" ]; then
        aws iam create-login-profile --user-name "$f" --password "$JELSZO" --password-reset-required >/dev/null 2>&1 || aws iam update-login-profile --user-name "$f" --password "$JELSZO" --password-reset-required
        aws iam attach-user-policy --user-name "$f" --policy-arn arn:aws:iam::aws:policy/IAMUserChangePassword
    fi
    # [KULCS] Parancssori kulcs, ha még nincs
    if [ -n "$KULCS" ] && [ "$(aws iam list-access-keys --user-name "$f" --query 'length(AccessKeyMetadata)' --output text)" = 0 ]; then
        (umask 077; aws iam create-access-key --user-name "$f" --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text > "kulcs_$f.txt"); echo "Kulcs: kulcs_$f.txt"
    fi
done
# [SZEREPKOR] Szerepkör virtuális géphez: ugyanaz a jog, a géphez a 4. blokk SZEREPKOR sora teszi hozzá
if [ -n "$SZEREPKOR" ]; then
    aws iam get-role --role-name "$SZEREPKOR" >/dev/null 2>&1 || aws iam create-role --role-name "$SZEREPKOR" --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
    aws iam attach-role-policy --role-name "$SZEREPKOR" --policy-arn "$JA"
    aws iam get-instance-profile --instance-profile-name "$SZEREPKOR" >/dev/null 2>&1 || { aws iam create-instance-profile --instance-profile-name "$SZEREPKOR" >/dev/null; aws iam add-role-to-instance-profile --instance-profile-name "$SZEREPKOR" --role-name "$SZEREPKOR"; }
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws iam get-group --group-name "$CSOPORT" --query 'Users[].{Tag:UserName,Letrehozva:CreateDate}' --output table
aws iam list-attached-group-policies --group-name "$CSOPORT" --query 'AttachedPolicies[].PolicyName' --output table
# [SAJAT_JOG] A saját jog szövege
[ -n "$SAJAT_JOG" ] && aws iam get-group-policy --group-name "$CSOPORT" --policy-name sajat --query PolicyDocument --output json
# [SZEREPKOR] A szerepkör
[ -n "$SZEREPKOR" ] && aws iam list-attached-role-policies --role-name "$SZEREPKOR" --query 'AttachedPolicies[].PolicyName' --output table
[ -n "$JELSZO" ] && echo "Belépés: https://$(aws sts get-caller-identity --query Account --output text).signin.aws.amazon.com/console"
