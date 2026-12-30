-- Panzio – a(z) 3. próbavizsga adatbázisa. SSMS: New Query, beillesztés, F5. Újra is futtatható: a régit törli, és elölről hozza létre.
USE master;
GO
IF DB_ID(N'Panzio') IS NOT NULL
BEGIN
    ALTER DATABASE Panzio SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Panzio;
END
GO
CREATE DATABASE Panzio;
GO
USE Panzio;
GO
CREATE TABLE szobak (
    id int IDENTITY(1,1) PRIMARY KEY,
    szam int NOT NULL,
    tipus nvarchar(30) NOT NULL,
    ferohely int NOT NULL,
    ar int NOT NULL
);
CREATE TABLE vendegek (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(60) NOT NULL,
    orszag nvarchar(40) NOT NULL,
    email nvarchar(80)
);
CREATE TABLE foglalasok (
    id int IDENTITY(1,1) PRIMARY KEY,
    vendeg_id int FOREIGN KEY REFERENCES vendegek(id),
    szoba_id int FOREIGN KEY REFERENCES szobak(id),
    erkezes date NOT NULL,
    tavozas date NOT NULL,
    fo int NOT NULL,
    fizetve int NOT NULL
);
CREATE TABLE fogyasztasok (
    id int IDENTITY(1,1) PRIMARY KEY,
    foglalas_id int FOREIGN KEY REFERENCES foglalasok(id),
    megnevezes nvarchar(40) NOT NULL,
    db int NOT NULL,
    ar int NOT NULL
);
INSERT INTO szobak (szam, tipus, ferohely, ar) VALUES
(101, N'egyágyas', 1, 14500),
(102, N'kétágyas', 2, 21900),
(103, N'kétágyas', 2, 21900),
(104, N'kétágyas balkonos', 2, 25900),
(201, N'kétágyas balkonos', 2, 26900),
(202, N'háromágyas', 3, 29900),
(203, N'családi', 4, 38500),
(204, N'családi balkonos', 5, 44900),
(301, N'lakosztály', 2, 54900),
(302, N'manzárd', 2, 18900);
INSERT INTO vendegek (nev, orszag, email) VALUES
(N'Kelemen Dóra', N'Magyarország', N'dora.kelemen@posta.pelda'),
(N'Hans Weber', N'Németország', N'h.weber@mail.pelda'),
(N'Papp Zsolt', N'Magyarország', NULL),
(N'Maria Novak', N'Szlovákia', N'm.novak@mail.pelda'),
(N'Kovács Lilla', N'Magyarország', N'lilla.kovacs@posta.pelda'),
(N'Pierre Martin', N'Franciaország', NULL),
(N'Juhász Erika', N'Magyarország', N'erika.juhasz@posta.pelda'),
(N'Anna Schmidt', N'Németország', N'a.schmidt@mail.pelda'),
(N'Tomasz Kowalski', N'Lengyelország', N't.kowalski@mail.pelda'),
(N'Kiss Balázs', N'Magyarország', NULL),
(N'Jan Dvorak', N'Csehország', N'j.dvorak@mail.pelda'),
(N'Szűcs Réka', N'Magyarország', N'reka.szucs@posta.pelda'),
(N'Katarzyna Zielinska', N'Lengyelország', NULL),
(N'Balla István', N'Magyarország', N'istvan.balla@posta.pelda'),
(N'Lukas Bauer', N'Ausztria', N'l.bauer@mail.pelda'),
(N'Klein Judit', N'Magyarország', N'judit.klein@posta.pelda');
INSERT INTO foglalasok (vendeg_id, szoba_id, erkezes, tavozas, fo, fizetve) VALUES
(1, 3, '20250522', '20250526', 1, 1),
(2, 7, '20250611', '20250615', 4, 1),
(5, 7, '20250621', '20250625', 2, 1),
(7, 5, '20250628', '20250702', 1, 1),
(4, 1, '20250714', '20250721', 1, 1),
(9, 5, '20250723', '20250725', 2, 1),
(3, 1, '20250803', '20250804', 1, 1),
(1, 4, '20250813', '20250815', 1, 1),
(12, 3, '20250824', '20250827', 1, 1),
(8, 3, '20250911', '20250914', 1, 1),
(6, 1, '20250924', '20250926', 1, 1),
(14, 9, '20251007', '20251009', 1, 1),
(10, 9, '20251024', '20251025', 2, 1),
(5, 9, '20251107', '20251108', 2, 1),
(2, 5, '20251122', '20251126', 2, 1),
(11, 6, '20251207', '20251212', 3, 1),
(15, 8, '20251216', '20251218', 3, 1),
(7, 8, '20251226', '20251230', 1, 1),
(1, 8, '20260103', '20260104', 2, 1),
(13, 8, '20260120', '20260123', 5, 1),
(9, 5, '20260208', '20260211', 2, 1),
(12, 7, '20260223', '20260302', 1, 1),
(4, 6, '20260315', '20260319', 1, 1),
(14, 2, '20260404', '20260409', 2, 1),
(8, 8, '20260415', '20260418', 3, 1),
(5, 4, '20260426', '20260501', 1, 1),
(2, 3, '20260503', '20260510', 2, 1),
(3, 5, '20260520', '20260525', 2, 1),
(6, 2, '20260603', '20260607', 1, 1),
(10, 3, '20260617', '20260618', 1, 1),
(1, 1, '20260702', '20260706', 1, 1),
(7, 9, '20260717', '20260722', 2, 0),
(12, 5, '20260725', '20260730', 2, 1),
(15, 6, '20260806', '20260807', 2, 1),
(5, 8, '20260823', '20260824', 5, 1),
(11, 5, '20260902', '20260905', 1, 1),
(14, 4, '20260922', '20260929', 1, 0),
(9, 2, '20261004', '20261008', 1, 1),
(2, 1, '20261015', '20261018', 1, 0),
(13, 7, '20261021', '20261022', 4, 0);
INSERT INTO fogyasztasok (foglalas_id, megnevezes, db, ar) VALUES
(1, N'reggeli', 4, 3900),
(1, N'parkolás', 2, 2500),
(1, N'szauna', 3, 4500),
(2, N'kerékpárbérlés', 2, 5900),
(2, N'szauna', 3, 4500),
(2, N'reggeli', 16, 3900),
(3, N'vacsora', 8, 6500),
(3, N'üdítő', 3, 890),
(3, N'kerékpárbérlés', 1, 5900),
(5, N'kerékpárbérlés', 3, 5900),
(5, N'masszázs', 3, 12900),
(7, N'parkolás', 2, 2500),
(7, N'masszázs', 2, 12900),
(8, N'reggeli', 2, 3900),
(8, N'vacsora', 2, 6500),
(9, N'vacsora', 3, 6500),
(9, N'reggeli', 3, 3900),
(9, N'parkolás', 2, 2500),
(10, N'kerékpárbérlés', 1, 5900),
(10, N'vacsora', 3, 6500),
(10, N'reggeli', 3, 3900),
(11, N'vacsora', 2, 6500),
(11, N'üdítő', 1, 890),
(13, N'kerékpárbérlés', 3, 5900),
(14, N'szauna', 3, 4500),
(15, N'üdítő', 2, 890),
(15, N'reggeli', 8, 3900),
(16, N'kerékpárbérlés', 2, 5900),
(16, N'szauna', 1, 4500),
(17, N'vacsora', 6, 6500),
(18, N'reggeli', 4, 3900),
(18, N'üdítő', 2, 890),
(20, N'parkolás', 2, 2500),
(20, N'szauna', 3, 4500),
(21, N'masszázs', 1, 12900),
(21, N'szauna', 2, 4500),
(21, N'reggeli', 6, 3900),
(22, N'reggeli', 7, 3900),
(22, N'vacsora', 7, 6500),
(23, N'reggeli', 4, 3900),
(24, N'parkolás', 3, 2500),
(25, N'vacsora', 9, 6500),
(27, N'reggeli', 14, 3900),
(27, N'masszázs', 2, 12900),
(28, N'vacsora', 10, 6500),
(28, N'parkolás', 2, 2500),
(29, N'reggeli', 4, 3900),
(29, N'szauna', 2, 4500),
(30, N'kerékpárbérlés', 2, 5900),
(30, N'reggeli', 1, 3900),
(31, N'vacsora', 4, 6500),
(32, N'vacsora', 10, 6500),
(32, N'üdítő', 1, 890),
(33, N'üdítő', 2, 890),
(33, N'kerékpárbérlés', 3, 5900),
(34, N'parkolás', 1, 2500),
(35, N'masszázs', 2, 12900),
(35, N'szauna', 3, 4500),
(38, N'reggeli', 4, 3900),
(40, N'masszázs', 3, 12900);
GO
