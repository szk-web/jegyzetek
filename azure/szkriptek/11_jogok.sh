#!/bin/bash
# 11_jogok.sh - AZURE: felhasználók, csoport (Microsoft Entra ID) és jogok (RBAC). Újra is futtatható. Saját fiókban megy, iskolai fiókban általában tiltott.
# ===== VÁLTOZÓK =====
CSOPORT='vizsga'                      # erőforráscsoport: a jog csak erre szól
TAGOK_CSOPORTJA='fejlesztok'          # a felhasználók csoportja; a jogot a csoport kapja, nem a felhasználó
FELHASZNALOK='kiss.anna nagy.bela'    # a csoport tagjai, szóközzel
JELSZO='Titok2026!'                   # az induló jelszavuk; első belépéskor cserélniük kell
SZEREP='Reader'                       # Reader: csak néz · Contributor: mindent kezel, jogot nem oszt · Owner: minden · 'Virtual Machine Contributor': csak a gépeket kezeli
#ELOFIZETES='igen'                    # ha a jog az egész előfizetésre szóljon, ne csak a csoportra
#ELVESZ='Contributor'                 # ha egy korábban adott jogot vissza kell venni - a szerep neve
# ===== PARANCSOK - nem kell átírni =====
DOMAIN=$(az ad signed-in-user show --query userPrincipalName --output tsv | sed 's/.*@//')
# [TAGOK_CSOPORTJA] A csoport
CSID=$(az ad group list --display-name "$TAGOK_CSOPORTJA" --query '[0].id' --output tsv)
[ -z "$CSID" ] && CSID=$(az ad group create --display-name "$TAGOK_CSOPORTJA" --mail-nickname "$TAGOK_CSOPORTJA" --query id --output tsv)
# [FELHASZNALOK JELSZO] A felhasználók, és a tagságuk
for f in $FELHASZNALOK; do
    U=$(az ad user list --upn "$f@$DOMAIN" --query '[0].id' --output tsv)
    [ -z "$U" ] && U=$(az ad user create --display-name "$f" --user-principal-name "$f@$DOMAIN" --password "$JELSZO" --force-change-password-next-sign-in true --query id --output tsv)
    [ "$(az ad group member check --group "$CSID" --member-id "$U" --query value --output tsv)" = true ] || az ad group member add --group "$CSID" --member-id "$U"
done
# [SZEREP] Mire szól a jog
MIRE=$(az group show --name "$CSOPORT" --query id --output tsv)
# [ELOFIZETES] Az egész előfizetésre
[ -n "$ELOFIZETES" ] && MIRE="/subscriptions/$(az account show --query id --output tsv)"
az role assignment create --assignee-object-id "$CSID" --assignee-principal-type Group --role "$SZEREP" --scope "$MIRE" --output none
# [ELVESZ] Jog visszavonása
[ -n "$ELVESZ" ] && az role assignment delete --assignee "$CSID" --role "$ELVESZ" --scope "$MIRE"
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az ad group member list --group "$CSID" --query '[].{Nev:displayName,Belepes:userPrincipalName}' --output table
az role assignment list --scope "$MIRE" --query '[].{Kinek:principalName,Szerep:roleDefinitionName,Mire:scope}' --output table
