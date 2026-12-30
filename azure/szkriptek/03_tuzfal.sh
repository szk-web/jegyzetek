#!/bin/bash
# 03_tuzfal.sh - AZURE: tűzfal (NSG, network security group): melyik port honnan érhető el. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='westeurope'                    # melyik régióban
CSOPORT='vizsga'                      # erőforráscsoport
NEV='web-nsg'                         # a tűzfal neve; ha nincs, létrehozza
PORTOK='22 80 443'                    # bárhonnan elérhető portok (ha nincs ilyen: '')
#CSAK_INNEN='3306|10.0.0.0/16'        # ha egy port csak egy hálózatból - port|honnan, szóközzel több is
#UDP='53'                             # ha UDP-port is kell - portok szóközzel
#PING='igen'                          # ha a gép pingelhető legyen
#TILT_KI='25'                         # ha kifelé tiltani kell egy portot - port
#LEZAR='22'                           # ha egy bárhonnan nyitott portot be kell zárni - port
#GEP='web1'                           # ha egy gépre kell rátenni - a gép neve
#ALHALOZAT='vizsga-vnet|belso1'       # ha egy egész alhálózatra kell rátenni - hálózat|alhálózat
# ===== PARANCSOK - nem kell átírni =====
az group create --name "$CSOPORT" --location "$REGIO" --output none
az network nsg show --resource-group "$CSOPORT" --name "$NEV" --output none 2>/dev/null ||
    az network nsg create --resource-group "$CSOPORT" --name "$NEV" --location "$REGIO" --output none
szabaly() {                           # szabaly név port protokoll honnan irány mit   (a kisebb priority az erősebb)
    local p; p=$(az network nsg rule list --resource-group "$CSOPORT" --nsg-name "$NEV" --query "[?name=='$1'].priority|[0]" --output tsv)
    [ -z "$p" ] && p=$(az network nsg rule list --resource-group "$CSOPORT" --nsg-name "$NEV" --query "max([?direction=='$5'].priority)" --output tsv) && p=$(( ${p:-290} + 10 ))
    az network nsg rule create --resource-group "$CSOPORT" --nsg-name "$NEV" --name "$1" --priority "$p" --destination-port-ranges "$2" --protocol "$3" --source-address-prefixes "$4" --direction "$5" --access "$6" --output none
}
# [PORTOK] Bárhonnan elérhető portok
for p in $PORTOK; do szabaly "be-tcp-$p" "$p" Tcp '*' Inbound Allow; done
# [CSAK_INNEN] Csak egy hálózatból
for x in $CSAK_INNEN; do szabaly "be-${x%%|*}-$(echo "${x#*|}" | tr './' '--')" "${x%%|*}" Tcp "${x#*|}" Inbound Allow; done
# [UDP] UDP-portok
for p in $UDP; do szabaly "be-udp-$p" "$p" Udp '*' Inbound Allow; done
# [PING] Ping
[ -n "$PING" ] && szabaly be-ping '*' Icmp '*' Inbound Allow
# [TILT_KI] Kifelé tiltott port
for p in $TILT_KI; do szabaly "ki-tilt-$p" "$p" '*' '*' Outbound Deny; done
# [LEZAR] Nyitott port bezárása
for p in $LEZAR; do az network nsg rule delete --resource-group "$CSOPORT" --nsg-name "$NEV" --name "be-tcp-$p"; done
# [GEP] A gép hálókártyájára
if [ -n "$GEP" ]; then
    K=$(az vm show --resource-group "$CSOPORT" --name "$GEP" --query 'networkProfile.networkInterfaces[0].id' --output tsv)
    az network nic update --ids "$K" --network-security-group "$NEV" --output none
fi
# [ALHALOZAT] Az egész alhálózatra
[ -n "$ALHALOZAT" ] && az network vnet subnet update --resource-group "$CSOPORT" --vnet-name "${ALHALOZAT%%|*}" --name "${ALHALOZAT#*|}" --network-security-group "$NEV" --output none
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az network nsg rule list --resource-group "$CSOPORT" --nsg-name "$NEV" --query 'sort_by([],&priority)[].{Erosseg:priority,Szabaly:name,Port:destinationPortRange,Protokoll:protocol,Honnan:sourceAddressPrefix,Irany:direction,Mit:access}' --output table
