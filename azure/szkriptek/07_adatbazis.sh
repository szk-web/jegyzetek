#!/bin/bash
# 07_adatbazis.sh - AZURE: kezelt adatbázis: létrehozás, tűzfal, betöltés. Újra is futtatható. A létrehozás 5-10 perc.
# ===== VÁLTOZÓK =====
REGIO='westeurope'                    # melyik régióban
CSOPORT='vizsga'                      # erőforráscsoport
NEV='szk-vizsga-db'                   # a szerver neve: kisbetű, szám, kötőjel; a világon egyedinek kell lennie
MOTOR='mysql'                         # mysql · postgres · mssql
FELHASZNALO='dbadmin'                 # a rendszergazda neve (admin, root, sa nem lehet)
JELSZO='Vizsga-Jelszo2026'            # a jelszava: legalább 8 karakter, nagybetű, kisbetű, szám
ADATBAZIS='bolt'                      # ezt az üres adatbázist létrehozza benne
#SAJAT_IP='igen'                      # ha innen, a Cloud Shellből is el kell érni
#MINDENKI='igen'                      # ha bárhonnan el kell érni
#BETOLT='bolt.sql'                    # ha egy .sql fájlt be kell tölteni (a SAJAT_IP vagy a MINDENKI is kell) - fájl
# ===== PARANCSOK - nem kell átírni =====
az group create --name "$CSOPORT" --location "$REGIO" --output none
# [MOTOR] MySQL
if [ "$MOTOR" = mysql ]; then
    az mysql flexible-server show --resource-group "$CSOPORT" --name "$NEV" --output none 2>/dev/null ||
        az mysql flexible-server create --resource-group "$CSOPORT" --name "$NEV" --location "$REGIO" --admin-user "$FELHASZNALO" --admin-password "$JELSZO" --tier Burstable --sku-name Standard_B1ms --storage-size 32 --public-access None --yes --output none || exit 1
    az mysql flexible-server db create --resource-group "$CSOPORT" --server-name "$NEV" --database-name "$ADATBAZIS" --output none
    CIM="$NEV.mysql.database.azure.com"; BE="mysql -h $CIM -u $FELHASZNALO -p'$JELSZO' --ssl-mode=REQUIRED $ADATBAZIS"
fi
# [MOTOR] PostgreSQL
if [ "$MOTOR" = postgres ]; then
    az postgres flexible-server show --resource-group "$CSOPORT" --name "$NEV" --output none 2>/dev/null ||
        az postgres flexible-server create --resource-group "$CSOPORT" --name "$NEV" --location "$REGIO" --admin-user "$FELHASZNALO" --admin-password "$JELSZO" --tier Burstable --sku-name Standard_B1ms --storage-size 32 --public-access None --yes --output none || exit 1
    az postgres flexible-server db create --resource-group "$CSOPORT" --server-name "$NEV" --name "$ADATBAZIS" --output none
    CIM="$NEV.postgres.database.azure.com"; BE="psql 'host=$CIM port=5432 dbname=$ADATBAZIS user=$FELHASZNALO password=$JELSZO sslmode=require'"
fi
# [MOTOR] SQL Server (Azure SQL Database)
if [ "$MOTOR" = mssql ]; then
    az sql server show --resource-group "$CSOPORT" --name "$NEV" --output none 2>/dev/null ||
        az sql server create --resource-group "$CSOPORT" --name "$NEV" --location "$REGIO" --admin-user "$FELHASZNALO" --admin-password "$JELSZO" --output none || exit 1
    az sql db show --resource-group "$CSOPORT" --server "$NEV" --name "$ADATBAZIS" --output none 2>/dev/null ||
        az sql db create --resource-group "$CSOPORT" --server "$NEV" --name "$ADATBAZIS" --service-objective Basic --backup-storage-redundancy Local --output none
    CIM="$NEV.database.windows.net"; BE="sqlcmd -S $CIM -d $ADATBAZIS -U $FELHASZNALO -P '$JELSZO' -C"
fi
szabaly() {                           # szabaly név első-IP utolsó-IP
    case $MOTOR in
        mysql) az mysql flexible-server firewall-rule create --resource-group "$CSOPORT" --name "$NEV" --rule-name "$1" --start-ip-address "$2" --end-ip-address "$3" --output none;;
        postgres) az postgres flexible-server firewall-rule create --resource-group "$CSOPORT" --server-name "$NEV" --name "$1" --start-ip-address "$2" --end-ip-address "$3" --output none;;
        mssql) az sql server firewall-rule create --resource-group "$CSOPORT" --server "$NEV" --name "$1" --start-ip-address "$2" --end-ip-address "$3" --output none;;
    esac
}
# [SAJAT_IP] Tűzfal: innen elérhető
if [ -n "$SAJAT_IP" ]; then S=$(curl -s -m 10 https://api.ipify.org); szabaly cloudshell "$S" "$S"; fi
# [MINDENKI] Tűzfal: bárhonnan elérhető
[ -n "$MINDENKI" ] && szabaly mindenki 0.0.0.0 255.255.255.255
# [BETOLT] Az .sql fájl betöltése
if [ -n "$BETOLT" ]; then
    case $MOTOR in
        mysql) mysql -h "$CIM" -u "$FELHASZNALO" -p"$JELSZO" --ssl-mode=REQUIRED "$ADATBAZIS" < "$BETOLT" && mysql -h "$CIM" -u "$FELHASZNALO" -p"$JELSZO" --ssl-mode=REQUIRED "$ADATBAZIS" -e 'SHOW TABLES';;
        postgres) PGPASSWORD="$JELSZO" psql "host=$CIM dbname=$ADATBAZIS user=$FELHASZNALO sslmode=require" -f "$BETOLT" -c '\dt';;
        mssql) sqlcmd -S "$CIM" -d "$ADATBAZIS" -U "$FELHASZNALO" -P "$JELSZO" -C -i "$BETOLT" && sqlcmd -S "$CIM" -d "$ADATBAZIS" -U "$FELHASZNALO" -P "$JELSZO" -C -Q 'SELECT name FROM sys.tables';;
    esac
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
az resource list --resource-group "$CSOPORT" --query "[?contains(type,'DBforMySQL')||contains(type,'DBforPostgreSQL')||contains(type,'Microsoft.Sql/')].{Nev:name,Tipus:type,Regio:location}" --output table
echo "Cím: $CIM"
echo "Belépés: $BE"
