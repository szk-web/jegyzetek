#!/bin/bash
# 08_terheles.sh - AZURE: terheléselosztó és automatikus skálázás (VM Scale Set): több webszerver egy cím mögött. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='westeurope'                    # melyik régióban
CSOPORT='vizsga'                      # erőforráscsoport
NEV='bolt'                            # minden neve ezzel kezdődik: bolt-gepek, bolt-lb…
OLDAL='<h1>Webbolt</h1>'              # a kezdőlap; alá minden gép kiírja a saját nevét
RENDSZER='Ubuntu2404'                 # a gépek rendszere
MERET='Standard_B1s'                  # a gépek mérete
DB='2'                                # ennyi gép induljon
#CEL_CPU='70'                         # ha a gépek száma a terhelést kövesse - e fölött újat indít (CPU %)
#MAX='4'                              # - és legfeljebb ennyi lehet (a DB a legkevesebb)
# ===== PARANCSOK - nem kell átírni =====
az group create --name "$CSOPORT" --location "$REGIO" --output none
# [OLDAL] A webszerver telepítése minden új gépen magától lefut
cat > indulo.txt <<VEGE2
#!/bin/bash
export DEBIAN_FRONTEND=noninteractive
apt-get update; apt-get -y install apache2
echo '<meta charset="utf-8">$OLDAL<p>'"\$(hostname)</p>" > /var/www/html/index.html
VEGE2
# [-] Tűzfal: csak a 80-as port
az network nsg create --resource-group "$CSOPORT" --name "$NEV-nsg" --location "$REGIO" --output none
az network nsg rule create --resource-group "$CSOPORT" --nsg-name "$NEV-nsg" --name be-tcp-80 --priority 300 --destination-port-ranges 80 --protocol Tcp --access Allow --direction Inbound --output none
# [DB MERET RENDSZER] A gépek és a terheléselosztó egyben
if ! az vmss show --resource-group "$CSOPORT" --name "$NEV-gepek" --output none 2>/dev/null; then
    az vmss create --resource-group "$CSOPORT" --name "$NEV-gepek" --location "$REGIO" --orchestration-mode Uniform --image "$RENDSZER" --vm-sku "$MERET" --instance-count "$DB" --admin-username azureuser --generate-ssh-keys \
        --upgrade-policy-mode Automatic --load-balancer "$NEV-lb" --lb-sku Standard --backend-pool-name "$NEV-pool" --public-ip-address "$NEV-ip" --nsg "$NEV-nsg" --custom-data indulo.txt --output none || exit 1
else az vmss scale --resource-group "$CSOPORT" --name "$NEV-gepek" --new-capacity "$DB" --output none; fi
# [-] Az elosztó: figyeli, melyik gép él, és szétosztja a 80-as portot
FE=$(az network lb show --resource-group "$CSOPORT" --name "$NEV-lb" --query 'frontendIPConfigurations[0].name' --output tsv)
az network lb probe create --resource-group "$CSOPORT" --lb-name "$NEV-lb" --name el --protocol Http --port 80 --path / --output none
az network lb rule create --resource-group "$CSOPORT" --lb-name "$NEV-lb" --name web --protocol Tcp --frontend-port 80 --backend-port 80 --frontend-ip-name "$FE" --backend-pool-name "$NEV-pool" --probe-name el --output none
# [CEL_CPU MAX] Automatikus skálázás
if [ -n "$CEL_CPU" ]; then
    az monitor autoscale create --resource-group "$CSOPORT" --name "$NEV-skala" --resource "$NEV-gepek" --resource-type Microsoft.Compute/virtualMachineScaleSets --min-count "$DB" --max-count "${MAX:-4}" --count "$DB" --output none
    az monitor autoscale rule create --resource-group "$CSOPORT" --autoscale-name "$NEV-skala" --condition "Percentage CPU > $CEL_CPU avg 5m" --scale out 1 --output none
    az monitor autoscale rule create --resource-group "$CSOPORT" --autoscale-name "$NEV-skala" --condition "Percentage CPU < $(( CEL_CPU / 2 )) avg 5m" --scale in 1 --output none
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az vmss list-instances --resource-group "$CSOPORT" --name "$NEV-gepek" --query '[].{Gep:name,Allapot:provisioningState,Friss:latestModelApplied}' --output table
C=$(az network public-ip show --resource-group "$CSOPORT" --name "$NEV-ip" --query ipAddress --output tsv)
echo "A gépek telepítésére várok (2-4 perc)…"
for k in $(seq 48); do curl -sf -m 5 "http://$C" >/dev/null && break; sleep 5; done
for k in 1 2 3 4 5 6; do curl -s -m 5 "http://$C" | grep -o '<p>[^<]*'; done
echo "Böngészőben: http://$C"
