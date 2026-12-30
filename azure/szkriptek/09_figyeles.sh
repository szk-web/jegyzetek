#!/bin/bash
# 09_figyeles.sh - AZURE: figyelés, riasztás (Azure Monitor). Újra is futtatható.
# ===== VÁLTOZÓK =====
CSOPORT='vizsga'                      # erőforráscsoport
GEP='web1'                            # melyik gépet figyelje - a neve
CPU='70'                              # riasszon, ha a processzor 5 perc átlagában ennyi % fölött van
#EMAIL='valaki@pelda.hu'              # ha e-mailt is küldjön
#KIESES='igen'                        # ha azt is jelezze, ha a gép nem elérhető
#LEALLIT='1900'                       # ha minden nap magától álljon le a gép - óra és perc (UTC, nálunk +1 vagy +2 óra)
#NAPLO='igen'                         # ha a gép processzorának utolsó 3 órája is kell, 5 percenként
# ===== PARANCSOK - nem kell átírni =====
ID=$(az vm show --resource-group "$CSOPORT" --name "$GEP" --query id --output tsv)
[ -z "$ID" ] && { echo "NINCS ILYEN GÉP: $GEP"; exit 1; }
KIT=()
# [EMAIL] Kinek szóljon
if [ -n "$EMAIL" ]; then
    az monitor action-group create --resource-group "$CSOPORT" --name ertesites --short-name ertesites --action email felelos "$EMAIL" --output none
    KIT=(--action ertesites)
fi
# [CPU] Riasztás magas processzorterhelésnél
az monitor metrics alert create --resource-group "$CSOPORT" --name "$GEP-cpu" --scopes "$ID" --condition "avg Percentage CPU > $CPU" --window-size 5m --evaluation-frequency 1m --severity 2 --description "$GEP: a processzor $CPU % fölött" "${KIT[@]}" --output none
# [KIESES] Riasztás, ha a gép nem elérhető
[ -n "$KIESES" ] && az monitor metrics alert create --resource-group "$CSOPORT" --name "$GEP-kieses" --scopes "$ID" --condition 'avg VmAvailabilityMetric < 1' --window-size 5m --evaluation-frequency 1m --severity 1 --description "$GEP nem elérhető" "${KIT[@]}" --output none
# [LEALLIT] Leállítás minden nap ugyanakkor
[ -n "$LEALLIT" ] && az vm auto-shutdown --resource-group "$CSOPORT" --name "$GEP" --time "$LEALLIT" --output none
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az monitor metrics alert list --resource-group "$CSOPORT" --query '[].{Riasztas:name,Bekapcsolva:enabled,Sulyossag:severity,Leiras:description}' --output table
# [NAPLO] Az utolsó 3 óra
[ -n "$NAPLO" ] && az monitor metrics list --resource "$ID" --metric 'Percentage CPU' --interval PT5M --offset 3h --aggregation Average --query 'value[0].timeseries[0].data[].{Mikor:timeStamp,CPU:average}' --output table
exit 0
