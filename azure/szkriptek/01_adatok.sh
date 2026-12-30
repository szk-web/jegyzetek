#!/bin/bash
# 01_adatok.sh - AZURE: a felhőben lévő dolgok fő adatai. Semmit nem változtat, bármikor futtatható.
# ===== VÁLTOZÓK =====
#CSOPORT='vizsga'                     # ha csak egy erőforráscsoport kell (nélküle az egész előfizetés)
#GEPEK='igen'                         # ha a virtuális gépek kellenek: név, méret, állapot, címek
#TERHELES='igen'                      # ha a gépek processzorterhelése is kell (az elmúlt óra átlaga)
#LEMEZEK='igen'                       # ha a lemezek kellenek: méret, állapot
#HALOZAT='igen'                       # ha a hálózat kell: VNetek és alhálózatok
#TUZFAL='igen'                        # ha a nyitott portok kellenek (NSG-szabályok)
#TAROLOK='igen'                       # ha a tárfiókok kellenek
#ADATBAZISOK='igen'                   # ha az adatbázis-szerverek kellenek
#FELHASZNALOK='igen'                  # ha a felhasználók kellenek (Microsoft Entra)
#CSV='gepek.csv'                      # ha a gépek listája CSV-fájlba is kell - fájlnév
#TOMORIT='adatok.tar.gz'              # ha az eredmény tömörítve is kell - fájlnév
# ===== PARANCSOK - nem kell átírni =====
CS=()
# [CSOPORT] Csak ez az erőforráscsoport
[ -n "$CSOPORT" ] && CS=(--resource-group "$CSOPORT")
F="azure_$(date +%Y-%m-%d_%H%M).txt"
{
echo "== FIÓK =="; date '+%Y-%m-%d %H:%M'
az account show --query '{Elofizetes:name,Azonosito:id,Felhasznalo:user.name}' --output table
echo; echo '== ERŐFORRÁSCSOPORTOK =='
az group list --query '[].{Nev:name,Regio:location,Allapot:properties.provisioningState}' --output table
# [GEPEK] Virtuális gépek
if [ -n "$GEPEK" ]; then
    echo; echo '== GÉPEK =='
    az vm list "${CS[@]}" --show-details --query '[].{Nev:name,Csoport:resourceGroup,Meret:hardwareProfile.vmSize,Allapot:powerState,Kulso:publicIps,Belso:privateIps}' --output table
fi
# [TERHELES] Processzorterhelés az elmúlt órában
if [ -n "$TERHELES" ]; then
    echo; echo '== PROCESSZOR, az elmúlt óra átlaga % =='
    for i in $(az vm list "${CS[@]}" --query '[].id' --output tsv); do
        echo "${i##*/}: $(az monitor metrics list --resource "$i" --metric 'Percentage CPU' --interval PT1H --aggregation Average --query 'value[0].timeseries[0].data[-1].average' --output tsv)"
    done
fi
# [LEMEZEK] Lemezek
if [ -n "$LEMEZEK" ]; then
    echo; echo '== LEMEZEK =='
    for c in ${CSOPORT:-$(az group list --query '[].name' --output tsv)}; do az disk list --resource-group "$c" --query '[].{Nev:name,Csoport:resourceGroup,GB:diskSizeGB,Tipus:sku.name,Allapot:diskState}' --output table; done
fi
# [HALOZAT] Hálózatok, alhálózatok
if [ -n "$HALOZAT" ]; then
    echo; echo '== HÁLÓZAT =='
    az network vnet list "${CS[@]}" --query '[].{Nev:name,Csoport:resourceGroup,Cim:addressSpace.addressPrefixes[0]}' --output table
    az network vnet list "${CS[@]}" --query '[].subnets[].{Alhalozat:name,Cim:addressPrefix||addressPrefixes[0]}' --output table
fi
# [TUZFAL] Tűzfalszabályok
if [ -n "$TUZFAL" ]; then
    echo; echo '== TŰZFAL =='
    az network nsg list "${CS[@]}" --query '[].securityRules[].{Szabaly:name,Port:destinationPortRange,Honnan:sourceAddressPrefix,Mit:access,Irany:direction}' --output table
fi
# [TAROLOK] Tárfiókok
if [ -n "$TAROLOK" ]; then
    echo; echo '== TÁRFIÓKOK =='
    az storage account list "${CS[@]}" --query '[].{Nev:name,Csoport:resourceGroup,Tipus:sku.name,Cim:primaryEndpoints.blob}' --output table
fi
# [ADATBAZISOK] Adatbázis-szerverek
if [ -n "$ADATBAZISOK" ]; then
    echo; echo '== ADATBÁZISOK =='
    az resource list "${CS[@]}" --query "[?contains(type,'DBforMySQL')||contains(type,'DBforPostgreSQL')||contains(type,'Microsoft.Sql/')].{Nev:name,Tipus:type,Regio:location}" --output table
fi
# [FELHASZNALOK] Felhasználók
if [ -n "$FELHASZNALOK" ]; then
    echo; echo '== FELHASZNÁLÓK =='
    az ad user list --query '[].{Nev:displayName,Belepes:userPrincipalName}' --output table
fi
} 2>&1 | tee "$F"
# [CSV] A gépek CSV-ben (vessző az elválasztó)
if [ -n "$CSV" ]; then
    { echo 'nev,csoport,meret,allapot,kulso_ip,belso_ip'; az vm list "${CS[@]}" --show-details --query '[].[name,resourceGroup,hardwareProfile.vmSize,powerState,publicIps,privateIps]' --output tsv | tr '\t' ','; } > "$CSV"
fi
# [TOMORIT] Minden eredmény tömörítve
[ -n "$TOMORIT" ] && tar -czf "$TOMORIT" "$F" $CSV
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
ls -lh "$F" $CSV $TOMORIT
