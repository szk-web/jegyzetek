#!/bin/bash
# 13_torles.sh - AZURE: leállítás, indítás, törlés. Alapból csak megmutatja, mi fut; csak azt törli, amit bekapcsolsz.
# ===== VÁLTOZÓK =====
CSOPORT='vizsga'                      # erőforráscsoport
#LEALLIT='web1'                       # ha gépet kell leállítani úgy, hogy ne kerüljön pénzbe (a lemeze megmarad) - nevek szóközzel
#INDIT='web1'                         # ha leállított gépet kell elindítani - nevek szóközzel
#GEP_TORLES='web1 web2'               # ha gépet kell véglegesen törölni, a lemezével, címével, tűzfalával - nevek szóközzel
#LEMEZ_TORLES='adat'                  # ha adatlemezt kell törölni - nevek szóközzel
#MINDENT_TOROL='igen'                 # ha az egész erőforráscsoport törölhető, mindennel, ami benne van (10 perc is lehet)
# ===== PARANCSOK - nem kell átírni =====
# [LEALLIT] Leállítás: a deallocate után nem fizetsz a gépért (a sima stop után igen!)
for g in $LEALLIT; do az vm deallocate --resource-group "$CSOPORT" --name "$g" --output none; done
# [INDIT] Indítás
for g in $INDIT; do az vm start --resource-group "$CSOPORT" --name "$g" --output none; done
# [GEP_TORLES] A gép és ami hozzá tartozott
for g in $GEP_TORLES; do
    D=$(az vm show --resource-group "$CSOPORT" --name "$g" --query storageProfile.osDisk.managedDisk.id --output tsv)
    K=$(az vm show --resource-group "$CSOPORT" --name "$g" --query 'networkProfile.networkInterfaces[0].id' --output tsv)
    [ -z "$K" ] && { echo "NINCS ILYEN GÉP: $g"; continue; }
    az vm delete --resource-group "$CSOPORT" --name "$g" --yes --output none
    az network nic delete --ids "$K"
    az network public-ip delete --resource-group "$CSOPORT" --name "$g-ip" 2>/dev/null
    az network nsg delete --resource-group "$CSOPORT" --name "$g-nsg" 2>/dev/null
    [ -n "$D" ] && az disk delete --ids "$D" --yes --output none
done
# [LEMEZ_TORLES] Adatlemez (előbb le kell venni a gépről, vagy a gépet törölni)
for l in $LEMEZ_TORLES; do
    G=$(az disk show --resource-group "$CSOPORT" --name "$l" --query managedBy --output tsv)
    [ -n "$G" ] && az vm disk detach --resource-group "$CSOPORT" --vm-name "${G##*/}" --name "$l" --output none
    az disk delete --resource-group "$CSOPORT" --name "$l" --yes --output none
done
# [MINDENT_TOROL] Az egész csoport
[ -n "$MINDENT_TOROL" ] && az group delete --name "$CSOPORT" --yes
# [-] Ellenőrzés: mi maradt
echo '== ELLENŐRZÉS =='
az group list --query '[].{Csoport:name,Regio:location,Allapot:properties.provisioningState}' --output table
az vm list --show-details --query '[].{Gep:name,Csoport:resourceGroup,Allapot:powerState}' --output table
az resource list --query '[].{Nev:name,Tipus:type,Csoport:resourceGroup}' --output table
