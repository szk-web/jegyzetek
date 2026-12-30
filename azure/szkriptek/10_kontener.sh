#!/bin/bash
# 10_kontener.sh - AZURE: konténer futtatása gép nélkül (Container Instances). Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='westeurope'                    # melyik régióban
CSOPORT='vizsga'                      # erőforráscsoport
NEV='web-kontener'                    # a konténer neve
KEP='mcr.microsoft.com/azuredocs/aci-helloworld'   # melyik képből (image)
PORT='80'                             # melyik porton érhető el
#NEVCIM='szk-kontener'                # ha neve is legyen az interneten (egyedinek kell lennie)
#VALTOZOK='NEV=Anna MOD=teszt'        # ha környezeti változókat kell átadni - NÉV=érték szóközzel
#PARANCS='uname -a'                   # ha futás közben egy parancsot is le kell benne futtatni
# ===== PARANCSOK - nem kell átírni =====
az group create --name "$CSOPORT" --location "$REGIO" --output none
OPC=()
# [NEVCIM] Név az interneten
[ -n "$NEVCIM" ] && OPC+=(--dns-name-label "$NEVCIM")
# [VALTOZOK] Környezeti változók
[ -n "$VALTOZOK" ] && OPC+=(--environment-variables $VALTOZOK)
az container create --resource-group "$CSOPORT" --name "$NEV" --location "$REGIO" --image "$KEP" --os-type Linux --cpu 1 --memory 1 --ports "$PORT" --ip-address Public --restart-policy OnFailure "${OPC[@]}" --output none || exit 1
# [PARANCS] Parancs a futó konténerben
[ -n "$PARANCS" ] && az container exec --resource-group "$CSOPORT" --name "$NEV" --exec-command "$PARANCS"
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az container show --resource-group "$CSOPORT" --name "$NEV" --query '{Nev:name,Allapot:instanceView.state,IP:ipAddress.ip,Cimnev:ipAddress.fqdn,Kep:containers[0].image}' --output table
C=$(az container show --resource-group "$CSOPORT" --name "$NEV" --query ipAddress.ip --output tsv)
for k in $(seq 12); do curl -sf -m 5 "http://$C:$PORT" | head -c 300 | grep . && break; sleep 5; done
echo; echo "Böngészőben: http://$C:$PORT"
az container logs --resource-group "$CSOPORT" --name "$NEV"
