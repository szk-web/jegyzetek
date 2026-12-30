#!/bin/bash
# 05_lemez.sh - AZURE: lemez egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
CSOPORT='vizsga'                      # erőforráscsoport
GEP='web1'                            # melyik géphez - a gép neve
LEMEZ='adat'                          # a lemez neve; ha még nincs, létrehozza
MERET_GB='16'                         # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
#KEPBOL='adat-20260315'               # ha az új lemez egy pillanatképből készüljön - a pillanatkép neve
#MAPPA='/adat'                        # ha a gépen belül is használatba kell venni (Linux): formázás, csatolás - mappa
#PILLANATKEP='igen'                   # ha pillanatkép (snapshot) is kell róla
# ===== PARANCSOK - nem kell átírni =====
MOST=$(az disk show --resource-group "$CSOPORT" --name "$LEMEZ" --query diskSizeGB --output tsv 2>/dev/null)
if [ -z "$MOST" ]; then
    FORRAS=()
    # [KEPBOL] Pillanatképből
    [ -n "$KEPBOL" ] && FORRAS=(--source "$KEPBOL")
    az disk create --resource-group "$CSOPORT" --name "$LEMEZ" --size-gb "$MERET_GB" --sku StandardSSD_LRS "${FORRAS[@]}" --output none || exit 1
elif [ "$MOST" -lt "$MERET_GB" ]; then
    echo "Növelés: $MOST GB -> $MERET_GB GB"
    if ! az disk update --resource-group "$CSOPORT" --name "$LEMEZ" --size-gb "$MERET_GB" --output none 2>/dev/null; then
        echo 'Futó gépen nem engedi: leállítom a gépet, növelem, és visszaindítom (2-3 perc)'
        az vm deallocate --resource-group "$CSOPORT" --name "$GEP" --output none
        az disk update --resource-group "$CSOPORT" --name "$LEMEZ" --size-gb "$MERET_GB" --output none
        az vm start --resource-group "$CSOPORT" --name "$GEP" --output none
    fi
fi
# [-] Csatolás a géphez, ha még nincs rajta
if [ -z "$(az vm show --resource-group "$CSOPORT" --name "$GEP" --query "storageProfile.dataDisks[?name=='$LEMEZ'].name|[0]" --output tsv)" ]; then
    az vm disk attach --resource-group "$CSOPORT" --vm-name "$GEP" --name "$LEMEZ" --output none
fi
LUN=$(az vm show --resource-group "$CSOPORT" --name "$GEP" --query "storageProfile.dataDisks[?name=='$LEMEZ'].lun|[0]" --output tsv)
# [MAPPA] A gépen belül: formázás (csak ha üres), csatolás, a növelés érvényesítése
if [ -n "$MAPPA" ]; then
    cat > lemez.sh <<VEGE2
for d in /dev/disk/azure/data/by-lun/$LUN /dev/disk/azure/scsi1/lun$LUN; do [ -e "\$d" ] && D=\$(readlink -f "\$d") && break; done
[ -z "\$D" ] && { echo 'NEM TALÁLOM A LEMEZT'; exit 1; }
blkid "\$D" >/dev/null || mkfs.ext4 -q "\$D"
mkdir -p '$MAPPA'
grep -q " $MAPPA " /etc/fstab || echo "UUID=\$(blkid -s UUID -o value "\$D") $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
mountpoint -q '$MAPPA' || mount '$MAPPA'
resize2fs "\$D" 2>/dev/null
df -h '$MAPPA'
VEGE2
    az vm run-command invoke --resource-group "$CSOPORT" --name "$GEP" --command-id RunShellScript --scripts @lemez.sh --query 'value[0].message' --output tsv
fi
# [PILLANATKEP] Pillanatkép, a nevében a dátummal
if [ -n "$PILLANATKEP" ]; then
    az snapshot create --resource-group "$CSOPORT" --name "$LEMEZ-$(date +%Y%m%d-%H%M)" --source "$LEMEZ" --incremental true --output none
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az disk show --resource-group "$CSOPORT" --name "$LEMEZ" --query '{Nev:name,GB:diskSizeGB,Tipus:sku.name,Allapot:diskState}' --output table
az vm show --resource-group "$CSOPORT" --name "$GEP" --query 'storageProfile.dataDisks[].{Lemez:name,LUN:lun,GB:diskSizeGB}' --output table
# [PILLANATKEP] A pillanatképek listája
[ -n "$PILLANATKEP" ] && az snapshot list --resource-group "$CSOPORT" --query '[].{Pillanatkep:name,GB:diskSizeGB,Allapot:provisioningState,Mikor:timeCreated}' --output table
exit 0
