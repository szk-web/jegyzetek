#!/bin/bash
# 02_halozat.sh - AZURE: saját hálózat (VNet): alhálózatok, internetkijárat. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='westeurope'                    # melyik régióban
CSOPORT='vizsga'                      # erőforráscsoport: minden ebbe kerül, és a végén egyben törölhető
PROJEKT='vizsga'                      # a hálózat neve ebből lesz: vizsga-vnet
HALO='10.0.0.0/16'                    # a teljes hálózat címtartománya
NYILVANOS1='10.0.1.0/24'              # első alhálózat (neve: nyilvanos1)
#NYILVANOS2='10.0.2.0/24'             # ha második is kell (neve: nyilvanos2)
#BELSO1='10.0.11.0/24'                # ha belső alhálózat is kell: innen nincs internet (neve: belso1)
#NAT='igen'                           # ha a belső gépek kiléphessenek az internetre (NAT gateway, óránként pénzbe kerül!)
#TARSHALO='masik-vnet'                # ha össze kell kötni egy másik hálózattal (peering) - annak a neve, ugyanebben a csoportban
# ===== PARANCSOK - nem kell átírni =====
az group create --name "$CSOPORT" --location "$REGIO" --output none
V="$PROJEKT-vnet"
# [HALO NYILVANOS1] A hálózat az első alhálózattal
az network vnet show --resource-group "$CSOPORT" --name "$V" --output none 2>/dev/null ||
    az network vnet create --resource-group "$CSOPORT" --name "$V" --location "$REGIO" --address-prefixes "$HALO" --subnet-name nyilvanos1 --subnet-prefixes "$NYILVANOS1" --output none
alhalo() {                            # alhalo név cím [további kapcsolók]
    local n=$1 c=$2; shift 2
    az network vnet subnet show --resource-group "$CSOPORT" --vnet-name "$V" --name "$n" --output none 2>/dev/null ||
        az network vnet subnet create --resource-group "$CSOPORT" --vnet-name "$V" --name "$n" --address-prefixes "$c" "$@" --output none
}
# [NYILVANOS2] Második alhálózat
[ -n "$NYILVANOS2" ] && alhalo nyilvanos2 "$NYILVANOS2"
# [BELSO1] Belső alhálózat: a gépei maguktól nem érik el az internetet
[ -n "$BELSO1" ] && alhalo belso1 "$BELSO1" --default-outbound false
# [NAT] NAT gateway a belső alhálózatnak
if [ -n "$NAT" ]; then
    az network public-ip create --resource-group "$CSOPORT" --name "$PROJEKT-nat-ip" --location "$REGIO" --sku Standard --allocation-method Static --output none
    az network nat gateway create --resource-group "$CSOPORT" --name "$PROJEKT-nat" --location "$REGIO" --public-ip-addresses "$PROJEKT-nat-ip" --idle-timeout 10 --output none
    az network vnet subnet update --resource-group "$CSOPORT" --vnet-name "$V" --name belso1 --nat-gateway "$PROJEKT-nat" --output none
fi
# [TARSHALO] Összekötés egy másik hálózattal, mindkét irányból
if [ -n "$TARSHALO" ]; then
    az network vnet peering create --resource-group "$CSOPORT" --name "$V-$TARSHALO" --vnet-name "$V" --remote-vnet "$TARSHALO" --allow-vnet-access --output none
    az network vnet peering create --resource-group "$CSOPORT" --name "$TARSHALO-$V" --vnet-name "$TARSHALO" --remote-vnet "$V" --allow-vnet-access --output none
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az network vnet show --resource-group "$CSOPORT" --name "$V" --query '{Nev:name,Cim:addressSpace.addressPrefixes[0],Allapot:provisioningState}' --output table
az network vnet subnet list --resource-group "$CSOPORT" --vnet-name "$V" --query "[].{Alhalozat:name,Cim:addressPrefix||addressPrefixes[0],NAT:natGateway.id!=null}" --output table
# [TARSHALO] Az összekötés állapota
[ -n "$TARSHALO" ] && az network vnet peering list --resource-group "$CSOPORT" --vnet-name "$V" --query '[].{Osszekotes:name,Allapot:peeringState}' --output table
exit 0
