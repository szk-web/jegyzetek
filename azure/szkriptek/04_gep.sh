#!/bin/bash
# 04_gep.sh - AZURE: virtuális gép: kulcs, tűzfal, gép, webszerver, fix cím. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='westeurope'                    # melyik régióban
CSOPORT='vizsga'                      # erőforráscsoport: minden ebbe kerül
NEV='web1'                            # a gép neve; több egyforma gép szóközzel: 'web1 web2'
RENDSZER='Ubuntu2404'                 # Ubuntu2404 · Debian11 · Win2022Datacenter
MERET='Standard_B1s'                  # a gép mérete (Windowshoz: Standard_B2s)
PORTOK='22 80'                        # bárhonnan elérhető portok (Windowshoz: 3389)
FELHASZNALO='azureuser'               # a belépő neve (admin, root nem lehet)
#JELSZO='Vizsga-Jelszo2026'           # ha jelszóval kell belépni (Windowsnál kötelező): legalább 12 karakter, nagybetű, kisbetű, szám
#HALOZAT='vizsga-vnet|nyilvanos1'     # ha a 2. blokk saját hálózatába kell - hálózat|alhálózat
#NINCS_KULSO_IP='igen'                # ha ne legyen nyilvános címe (belső gép)
#LEMEZ_GB='64'                        # ha nagyobb rendszerlemez kell - GB
#WEB='<h1>Szia!</h1>'                 # ha webszerver is kell rá, ezzel a kezdőlappal
#INDULO_SZKRIPT='telepit.sh'          # ha az első induláskor a saját szkripted fusson le rajta (Linux) - fájl
#NEVCIM='szk-web1'                    # ha neve is legyen az interneten: szk-web1.westeurope.cloudapp.azure.com (egyedinek kell lennie)
#SZEREPKOR='igen'                     # ha a gép más Azure-szolgáltatást is elér jelszó nélkül (managed identity, olvasási jog a csoportra)
# ===== PARANCSOK - nem kell átírni =====
az group create --name "$CSOPORT" --location "$REGIO" --output none
OPC=(--generate-ssh-keys)
# [JELSZO] Belépés jelszóval (Linuxon a kulcs is működik)
if [ -n "$JELSZO" ]; then case $RENDSZER in Win*) OPC=(--admin-password "$JELSZO");; *) OPC=(--admin-password "$JELSZO" --generate-ssh-keys --authentication-type all);; esac; fi
# [HALOZAT] Saját hálózat
[ -n "$HALOZAT" ] && OPC+=(--vnet-name "${HALOZAT%%|*}" --subnet "${HALOZAT#*|}")
# [LEMEZ_GB] Nagyobb rendszerlemez
[ -n "$LEMEZ_GB" ] && OPC+=(--os-disk-size-gb "$LEMEZ_GB")
# [WEB] Webszerver: ez a szkript a gép első indulásakor fut le
if [ -n "$WEB" ]; then
    cat > indulo.txt <<VEGE2
#!/bin/bash
export DEBIAN_FRONTEND=noninteractive
apt-get update; apt-get -y install apache2
echo '<meta charset="utf-8">$WEB<p>'"\$(hostname)</p>" > /var/www/html/index.html
VEGE2
fi
# [INDULO_SZKRIPT] A saját szkript a webszerver után
if [ -n "$INDULO_SZKRIPT" ]; then
    [ -n "$WEB" ] && sed 1d "$INDULO_SZKRIPT" >> indulo.txt || cp "$INDULO_SZKRIPT" indulo.txt
fi
# [WEB INDULO_SZKRIPT] Linuxnál az induló szkript a géppel együtt megy fel
if [ -n "$WEB$INDULO_SZKRIPT" ]; then case $RENDSZER in Win*) ;; *) OPC+=(--custom-data indulo.txt);; esac; fi
# [SZEREPKOR] Saját azonosító a gépnek
[ -n "$SZEREPKOR" ] && OPC+=(--assign-identity --role Reader --scope "$(az group show --name "$CSOPORT" --query id --output tsv)")
# [-] A gépek létrehozása; ami már van, azt elindítja
for n in $NEV; do
    if az vm show --resource-group "$CSOPORT" --name "$n" --output none 2>/dev/null; then
        echo "Már van $n, elindítom"; az vm start --resource-group "$CSOPORT" --name "$n" --output none; continue
    fi
    IP=(--public-ip-address "$n-ip" --public-ip-sku Standard)
    # [NINCS_KULSO_IP] Csak belső cím
    [ -n "$NINCS_KULSO_IP" ] && IP=(--public-ip-address '')
    # [NEVCIM] Név az interneten
    [ -n "$NEVCIM" ] && [ "$n" = "${NEV%% *}" ] && IP+=(--public-ip-address-dns-name "$NEVCIM")
    az vm create --resource-group "$CSOPORT" --name "$n" --location "$REGIO" --image "$RENDSZER" --size "$MERET" --admin-username "$FELHASZNALO" \
        --nsg "$n-nsg" --nsg-rule NONE "${IP[@]}" "${OPC[@]}" --output none || { echo "NEM JÖTT LÉTRE: $n (a hiba fent)"; continue; }
    [ -n "$PORTOK" ] && az vm open-port --resource-group "$CSOPORT" --name "$n" --port "$(echo $PORTOK | tr ' ' ',')" --priority 300 --output none
    # [WEB] Windowson az IIS utólag kerül fel
    if [ -n "$WEB" ]; then case $RENDSZER in Win*)
        az vm run-command invoke --resource-group "$CSOPORT" --name "$n" --command-id RunPowerShellScript --scripts "Install-WindowsFeature Web-Server; Set-Content C:\\inetpub\\wwwroot\\index.html '$WEB' -Encoding UTF8" --output none;; esac; fi
done
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az vm list --resource-group "$CSOPORT" --show-details --query '[].{Nev:name,Meret:hardwareProfile.vmSize,Allapot:powerState,Kulso:publicIps,Belso:privateIps,Cimnev:fqdns}' --output table
for n in $NEV; do
    A=$(az vm show --resource-group "$CSOPORT" --name "$n" --show-details --query publicIps --output tsv)
    [ -z "$A" ] && { echo "$n: nincs nyilvános címe, csak a hálózaton belülről érhető el"; continue; }
    case $RENDSZER in
        Win*) echo "Távoli asztal: $A  $FELHASZNALO  $JELSZO";;
        *) for k in $(seq 20); do ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o BatchMode=yes -o ConnectTimeout=5 "$FELHASZNALO@$A" 'hostname; . /etc/os-release; echo "$PRETTY_NAME"; free -h | head -2' && break; sleep 5; done
           echo "Belépés: ssh $FELHASZNALO@$A";;
    esac
    # [WEB] A weboldal: telepítés után 1-2 percig is tarthat
    if [ -n "$WEB" ]; then
        for k in $(seq 40); do curl -sf -m 5 "http://$A" && break; sleep 5; done
        echo "Böngészőben: http://$A"
    fi
done
