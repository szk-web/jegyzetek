#!/bin/bash
# 06_tarolo.sh - AZURE: tároló (Blob Storage): feltöltés, tömörített mentés, letöltés, weboldal, megosztás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='westeurope'                    # melyik régióban
CSOPORT='vizsga'                      # erőforráscsoport
FIOK='szkvizsga'                      # a tárfiók neve: csak kisbetű és szám. A végére magától odakerül 6 karakter (egyedinek kell lennie)
TAROLO='mentes'                       # a tároló (container) neve a fiókban
#FELTOLT="$HOME/adat"                 # ha fájlt vagy mappát kell feltölteni - útvonal
#TOMORIT='igen'                       # ha a FELTOLT tömörítve, dátummal kerüljön fel (.tar.gz)
#LETOLT="$HOME/vissza"                # ha a tároló tartalmát le is kell tölteni - mappa
#VERZIOK='igen'                       # ha a felülírt, törölt fájlok régi változata is maradjon meg
#TORLES_NAP='30'                      # ha a régi fájlok maguktól törlődjenek - hány nap után
#WEBOLDAL='<h1>Szia!</h1>'            # ha nyilvános weboldal kell a tárolóból, ezzel a kezdőlappal
#MEGOSZT='feljegyzes.txt'             # ha egy feltöltött fájlt ideiglenes linkkel kell megosztani (24 óra) - fájl neve a tárolóban
# ===== PARANCSOK - nem kell átírni =====
F="$FIOK$(az account show --query id --output tsv | md5sum | cut -c1-6)"
az group create --name "$CSOPORT" --location "$REGIO" --output none
az storage account show --resource-group "$CSOPORT" --name "$F" --output none 2>/dev/null ||
    az storage account create --resource-group "$CSOPORT" --name "$F" --location "$REGIO" --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 --output none || exit 1
# A kulcs környezeti változóban: a többi parancs innen veszi
export AZURE_STORAGE_ACCOUNT="$F" AZURE_STORAGE_KEY="$(az storage account keys list --resource-group "$CSOPORT" --account-name "$F" --query '[0].value' --output tsv)"
az storage container create --name "$TAROLO" --output none
# [VERZIOK] Régi változatok megőrzése
[ -n "$VERZIOK" ] && az storage account blob-service-properties update --resource-group "$CSOPORT" --account-name "$F" --enable-versioning true --enable-delete-retention true --delete-retention-days 7 --output none
# [FELTOLT] Feltöltés
if [ -n "$FELTOLT" ]; then
    [ -e "$FELTOLT" ] || { echo "NINCS ILYEN FÁJL VAGY MAPPA: $FELTOLT"; exit 1; }
    # [TOMORIT] Tömörítve, dátummal
    if [ -n "$TOMORIT" ]; then
        M="$(basename "$FELTOLT")_$(date +%Y-%m-%d_%H%M).tar.gz"; tar -czf "/tmp/$M" -C "$(dirname "$FELTOLT")" "$(basename "$FELTOLT")"; FELTOLT="/tmp/$M"
    fi
    if [ -d "$FELTOLT" ]; then az storage blob upload-batch --destination "$TAROLO" --source "$FELTOLT" --overwrite true --output none
    else az storage blob upload --container-name "$TAROLO" --file "$FELTOLT" --name "$(basename "$FELTOLT")" --overwrite true --output none; fi
fi
# [LETOLT] Letöltés
if [ -n "$LETOLT" ]; then mkdir -p "$LETOLT"; az storage blob download-batch --destination "$LETOLT" --source "$TAROLO" --overwrite true --output none; ls -lR "$LETOLT"; fi
# [TORLES_NAP] Automatikus törlés
if [ -n "$TORLES_NAP" ]; then
    echo '{"rules":[{"enabled":true,"name":"torles","type":"Lifecycle","definition":{"filters":{"blobTypes":["blockBlob"]},"actions":{"baseBlob":{"delete":{"daysAfterModificationGreaterThan":'"$TORLES_NAP"'}}}}}]}' > szabaly.json
    az storage account management-policy create --resource-group "$CSOPORT" --account-name "$F" --policy @szabaly.json --output none
fi
# [WEBOLDAL] Statikus weboldal
if [ -n "$WEBOLDAL" ]; then
    echo "<meta charset=\"utf-8\">$WEBOLDAL" > /tmp/index.html
    az storage blob service-properties update --static-website true --index-document index.html --404-document index.html --output none
    az storage blob upload --container-name '$web' --file /tmp/index.html --name index.html --content-type text/html --overwrite true --output none
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
echo "Tárfiók: $F, tároló: $TAROLO"
az storage blob list --container-name "$TAROLO" --query '[].{Fajl:name,Bajt:properties.contentLength,Mikor:properties.lastModified}' --output table
# [WEBOLDAL] A weboldal címe
if [ -n "$WEBOLDAL" ]; then
    C=$(az storage account show --resource-group "$CSOPORT" --name "$F" --query primaryEndpoints.web --output tsv)
    for k in $(seq 12); do curl -sf -m 5 "$C" && break; sleep 5; done; echo; echo "Böngészőben: $C"
fi
# [MEGOSZT] Ideiglenes link (SAS), 24 óráig él
[ -n "$MEGOSZT" ] && az storage blob generate-sas --container-name "$TAROLO" --name "$MEGOSZT" --permissions r --expiry "$(date -u -d '+24 hours' +%Y-%m-%dT%H:%MZ)" --https-only --full-uri --output tsv
exit 0
