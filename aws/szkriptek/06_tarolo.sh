#!/bin/bash
# 06_tarolo.sh - AWS: tároló (S3): feltöltés, tömörített mentés, letöltés, weboldal, megosztás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
TAROLO='szk-vizsga'                   # a tároló neve: kisbetű, szám, kötőjel. A végére magától odakerül a fiókszám (egyedinek kell lennie)
#FELTOLT='/home/cloudshell-user/adat' # ha fájlt vagy mappát kell feltölteni - útvonal
#TOMORIT='igen'                       # ha a FELTOLT tömörítve, dátummal kerüljön fel (.tar.gz)
#LETOLT='/home/cloudshell-user/vissza' # ha a tároló tartalmát le is kell tölteni - mappa
#VERZIOK='igen'                       # ha a felülírt, törölt fájlok régi változata is maradjon meg
#TORLES_NAP='30'                      # ha a régi fájlok maguktól törlődjenek - hány nap után
#WEBOLDAL='<h1>Szia!</h1>'            # ha nyilvános weboldal kell a tárolóból, ezzel a kezdőlappal
#MEGOSZT='feljegyzes.txt'             # ha egy feltöltött fájlt ideiglenes linkkel kell megosztani (24 óra) - fájl neve a tárolóban
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] A tároló; ha már van, azt használja
T="$TAROLO-$(aws sts get-caller-identity --query Account --output text)"
aws s3api head-bucket --bucket "$T" >/dev/null 2>&1 || aws s3 mb "s3://$T"
# [VERZIOK] Verziókövetés
[ -n "$VERZIOK" ] && aws s3api put-bucket-versioning --bucket "$T" --versioning-configuration Status=Enabled
# [FELTOLT] Feltöltés: fájl, mappa, vagy tömörítve
if [ -n "$FELTOLT" ]; then
    B=$(basename "$FELTOLT")
    if [ ! -e "$FELTOLT" ]; then echo "NINCS ILYEN: $FELTOLT"
    elif [ -n "$TOMORIT" ]; then
        F="${B}_$(date +%Y-%m-%d_%H%M%S).tar.gz"
        tar -C "$(dirname "$FELTOLT")" -czf "/tmp/$F" "$B" && tar -tzf "/tmp/$F" | head && aws s3 cp "/tmp/$F" "s3://$T/mentes/$F" --no-progress
    elif [ -d "$FELTOLT" ]; then aws s3 sync "$FELTOLT" "s3://$T/$B/" --no-progress
    else aws s3 cp "$FELTOLT" "s3://$T/$B" --no-progress
    fi
fi
# [TORLES_NAP] Régi fájlok törlése
[ -n "$TORLES_NAP" ] && aws s3api put-bucket-lifecycle-configuration --bucket "$T" --lifecycle-configuration "{\"Rules\":[{\"ID\":\"regiek\",\"Status\":\"Enabled\",\"Filter\":{\"Prefix\":\"\"},\"Expiration\":{\"Days\":$TORLES_NAP}}]}"
# [WEBOLDAL] Nyilvános weboldal: a tiltás kikapcsolása, olvasási jog mindenkinek
if [ -n "$WEBOLDAL" ]; then
    echo "<meta charset=\"utf-8\">$WEBOLDAL" > /tmp/index.html; aws s3 cp /tmp/index.html "s3://$T/index.html" --content-type text/html --no-progress
    aws s3api put-public-access-block --bucket "$T" --public-access-block-configuration BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false
    sleep 3
    aws s3api put-bucket-policy --bucket "$T" --policy "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::$T/*\"}]}"
    aws s3 website "s3://$T" --index-document index.html
    case $REGIO in us-east-1|us-west-?|eu-west-1|ap-southeast-[12]|ap-northeast-1|sa-east-1) CIM="http://$T.s3-website-$REGIO.amazonaws.com";; *) CIM="http://$T.s3-website.$REGIO.amazonaws.com";; esac
fi
# [LETOLT] Letöltés
[ -n "$LETOLT" ] && mkdir -p "$LETOLT" && aws s3 sync "s3://$T" "$LETOLT" --no-progress
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
echo "Tároló: $T"
aws s3 ls "s3://$T" --recursive --summarize --human-readable
# [VERZIOK] A verziókövetés állapota
[ -n "$VERZIOK" ] && aws s3api get-bucket-versioning --bucket "$T" --output text
# [WEBOLDAL] A weboldal
[ -n "$WEBOLDAL" ] && echo "Weboldal: $CIM" && curl -s -m 10 "$CIM"
# [MEGOSZT] Ideiglenes link, 24 óráig (Learner Labban a labor végéig) jó
[ -n "$MEGOSZT" ] && aws s3 presign "s3://$T/$MEGOSZT" --expires-in 86400
# [LETOLT] A letöltött fájlok
[ -n "$LETOLT" ] && find "$LETOLT" -type f | head -20
