# GYAKORLÓ ADATBÁZISOK az SQL Serverre: Gyakorlo, foldrajz, tagdij, repter
# Nem kérdez semmit, újra is futtatható: ami már megvan, azt lecseréli az eredetire.
$PELDANY = '.\SQLEXPRESS'                                # melyik SQL Serverre
$MIT = 'Gyakorlo', 'foldrajz', 'tagdij', 'repter'       # ami nem kell, vedd ki a sorból (a repter 1-3 perc)
$INFO = 'https://infojegyzet.hu/webszerkesztes/mysql/'
$FORRAS = @{
    Gyakorlo = @('https://szk-web.github.io/jegyzetek/sql/gyakorlo.sql')
    foldrajz = @("${INFO}orszagok/orszagok.txt")
    tagdij   = @("${INFO}tagdij/tagdij.txt")
    repter   = @("${INFO}repter/sql/countries.sql", "${INFO}repter/sql/regions.sql", "${INFO}repter/sql/airports.sql", "${INFO}repter/sql/runways.sql")
}
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Letöltés; az ékezetek UTF-8 vagy régi közép-európai kódolással is jók lesznek
function Letolt([string]$cim) {
    $b = (New-Object Net.WebClient).DownloadData($cim)
    try { (New-Object Text.UTF8Encoding($false, $true)).GetString($b).TrimStart([char]0xFEFF) }
    catch { [Text.Encoding]::GetEncoding(1250).GetString($b) }
}
# MySQL-mentés átírása SQL Serverre: kötegek listája
function Atir([string]$t) {
    $ki = New-Object 'System.Collections.Generic.List[string]'; $adat = New-Object 'System.Collections.Generic.List[string]'
    $fej = ''; $gyujt = $null
    $ment = { if ($adat.Count) { $ki.Add($fej + ' VALUES' + "`n" + ($adat -join ",`n") + ';'); $adat.Clear() } }
    foreach ($l in ($t -split "`r?`n")) {
        if ($null -ne $gyujt) {                                                  # CREATE TABLE vagy ALTER TABLE közepén vagyunk
            $gyujt += "`n" + $l
            if ($l -notmatch ';\s*$') { continue }
            $s = $gyujt; $gyujt = $null
            if ($s -match '^\s*ALTER' -and $s -notmatch 'ADD PRIMARY KEY') { continue }
            $s = $s -replace '`([^`]+)`', '[$1]' -replace '(?i)\s+(collate|character set)\s+\w+', '' -replace '(?i)\s+auto_increment', '' -replace '(?i)\s+unsigned', '' -replace "(?i)\s+default\s+('[^']*'|NULL|[\d.]+)", '' -replace "(?i)\s+comment\s+'[^']*'", ''
            $s = $s -replace '(?i)\b(tiny|small|medium)?int\(\d+\)', 'int' -replace '(?i)\bbigint\(\d+\)', 'bigint' -replace '(?i)\bdouble\b', 'float' -replace '(?i)\b(?:var)?char\((\d+)\)', 'nvarchar($1)' -replace '(?i)\b(tiny|medium|long)?text\b', 'nvarchar(max)'
            $s = $s -replace '(?im)^\s*(UNIQUE |FULLTEXT )?KEY .*$', '' -replace ',(\s*\)\s*ENGINE)', '$1' -replace '(?i)\)\s*ENGINE[^;]*;', ');' -replace '(?i)PRIMARY KEY\s+\(', 'PRIMARY KEY ('
            if ($s -match '^\s*ALTER') { & $ment; $s = $s -replace ',\s*ADD (UNIQUE )?KEY[^;]*', '' }
            $ki.Add($s); continue
        }
        if ($l -match '^\s*(CREATE TABLE|ALTER TABLE)') { & $ment; $gyujt = $l; if ($l -match ';\s*$') { $gyujt = $null }; continue }
        if ($l -match '^\s*INSERT INTO') {
            $p = $l.IndexOf('VALUES'); $f = ($l.Substring(0, $p) -replace '`([^`]+)`', '[$1]').Trim(); $l = $l.Substring($p + 6).Trim()
            if ($f -ne $fej) { & $ment; $fej = $f }
        }
        if ($l -notmatch '^\s*\(') { continue }
        $l = $l.Trim() -replace '[,;]$', ''
        if ($l.Contains('\')) { $l = $l.Replace("\'", "''").Replace('\"', '"').Replace('\r\n', ' ').Replace('\n', ' ').Replace('\r', ' ').Replace('\\', '\') }
        $l = [regex]::Replace($l, "'((?:[^']|'')*)'", "N'`$1'") -replace "N'0000-00-00[^']*'", 'NULL'
        $adat.Add($l); if ($adat.Count -ge 500) { & $ment }
    }
    & $ment
    , $ki
}
function Futtat($kapcsolat, [string]$sql) {
    foreach ($k in [regex]::Split($sql, '(?im)^\s*GO\s*$')) {
        if (-not $k.Trim()) { continue }
        $p = $kapcsolat.CreateCommand(); $p.CommandText = $k; $p.CommandTimeout = 300; [void]$p.ExecuteNonQuery()
    }
}

# Ha a szolgáltatás nem fut, elindítja (ehhez kell a rendszergazdai ablak)
$sz = Get-Service -Name ('MSSQL$' + $PELDANY.Split('\')[-1]) -ErrorAction SilentlyContinue
if ($sz -and $sz.Status -ne 'Running') { Start-Service -InputObject $sz; $sz.WaitForStatus('Running', '00:01:00') }
$k = New-Object System.Data.SqlClient.SqlConnection "Server=$PELDANY;Database=master;Integrated Security=true;TrustServerCertificate=true;Pooling=false"
$k.Open()
try {
    foreach ($d in $MIT) {
        "$(Get-Date -Format 'HH:mm:ss')  $d ..."
        if ($d -eq 'Gyakorlo') { Futtat $k (Letolt $FORRAS[$d][0]); $k.ChangeDatabase('master'); continue }
        Futtat $k "IF DB_ID(N'$d') IS NOT NULL BEGIN ALTER DATABASE [$d] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$d]; END; CREATE DATABASE [$d];"
        $k.ChangeDatabase($d); Futtat $k 'SET DATEFORMAT ymd; SET NOCOUNT ON;'
        foreach ($c in $FORRAS[$d]) { foreach ($s in (Atir (Letolt $c))) { Futtat $k $s } }
        $k.ChangeDatabase('master')
    }
    # Ellenőrzés: táblák és sorok száma
    foreach ($d in $MIT) {
        $a = New-Object System.Data.SqlClient.SqlDataAdapter "SELECT N'$d' AS adatbazis, t.name AS tabla, SUM(p.rows) AS sorok FROM [$d].sys.tables AS t JOIN [$d].sys.partitions AS p ON p.object_id = t.object_id AND p.index_id IN (0, 1) GROUP BY t.name ORDER BY t.name", $k
        $t = New-Object System.Data.DataTable; [void]$a.Fill($t); $t | Format-Table -AutoSize
    }
}
finally { $k.Close() }
'KESZ'
