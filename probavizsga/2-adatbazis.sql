-- Szerviz – a(z) 2. próbavizsga adatbázisa. SSMS: New Query, beillesztés, F5. Újra is futtatható: a régit törli, és elölről hozza létre.
USE master;
GO
IF DB_ID(N'Szerviz') IS NOT NULL
BEGIN
    ALTER DATABASE Szerviz SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Szerviz;
END
GO
CREATE DATABASE Szerviz;
GO
USE Szerviz;
GO
CREATE TABLE ugyfelek (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(60) NOT NULL,
    telefon nvarchar(20),
    varos nvarchar(40)
);
CREATE TABLE kerekparok (
    id int IDENTITY(1,1) PRIMARY KEY,
    ugyfel_id int FOREIGN KEY REFERENCES ugyfelek(id),
    marka nvarchar(30) NOT NULL,
    tipus nvarchar(40),
    evjarat int
);
CREATE TABLE szerelok (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(60) NOT NULL,
    oradij int NOT NULL,
    belepett date
);
CREATE TABLE javitasok (
    id int IDENTITY(1,1) PRIMARY KEY,
    kerekpar_id int FOREIGN KEY REFERENCES kerekparok(id),
    szerelo_id int FOREIGN KEY REFERENCES szerelok(id),
    felvetel date NOT NULL,
    kesz date,
    leiras nvarchar(80),
    munkaora decimal(4,1) NOT NULL,
    alkatresz_ar int NOT NULL
);
INSERT INTO ugyfelek (nev, telefon, varos) VALUES
(N'Barta Zoltán', N'30/555-0101', N'Eger'),
(N'Csonka Ágnes', N'20/555-0102', N'Eger'),
(N'Deák Milán', NULL, N'Gyöngyös'),
(N'Erdős Tamara', N'70/555-0104', N'Eger'),
(N'Fodor Imre', N'30/555-0105', N'Füzesabony'),
(N'Gulyás Petra', N'20/555-0106', N'Eger'),
(N'Hajdu Norbert', NULL, N'Gyöngyös'),
(N'Illés Kata', N'30/555-0108', N'Eger'),
(N'Jakab Rudolf', N'70/555-0109', N'Heves'),
(N'Kelemen Sára', N'20/555-0110', N'Eger'),
(N'Lengyel Máté', N'30/555-0111', N'Füzesabony'),
(N'Magyar Dorina', N'30/555-0112', N'Eger'),
(N'Novák Ervin', NULL, N'Heves'),
(N'Orbán Lívia', N'20/555-0114', N'Eger'),
(N'Pásztor Ádám', N'70/555-0115', N'Gyöngyös'),
(N'Rózsa Vivien', N'30/555-0116', N'Eger');
INSERT INTO kerekparok (ugyfel_id, marka, tipus, evjarat) VALUES
(1, N'Schwinn', N'városi', 2019),
(1, N'Merida', N'hegyi', 2021),
(2, N'Csepel', N'túra', 1998),
(3, N'Cube', N'hegyi', 2022),
(4, N'Schwinn', N'trekking', 2017),
(5, N'KTM', N'trekking', 2020),
(5, N'Schwinn', N'gyerek', 2023),
(6, N'Merida', N'országúti', 2018),
(7, N'Trek', N'országúti', 2024),
(8, N'Schwinn', N'városi', 2012),
(8, N'Cube', N'trekking', 2020),
(9, N'Csepel', N'városi', 2005),
(10, N'Merida', N'hegyi', 2016),
(10, N'KTM', N'városi', 2022),
(11, N'Cube', N'országúti', 2021),
(12, N'Schwinn', N'hegyi', 2014),
(12, N'Merida', N'trekking', 2023),
(14, N'Trek', N'városi', 2011),
(14, N'Schwinn', N'városi', 2020),
(15, N'Merida', N'városi', 2019),
(15, N'Cube', N'hegyi', 2025),
(4, N'KTM', N'hegyi', 2024);
INSERT INTO szerelok (nev, oradij, belepett) VALUES
(N'Bognár Attila', 6800, '20140401'),
(N'Hegedűs Laura', 6200, '20180917'),
(N'Sipos Gergő', 5600, '20210308'),
(N'Török Dávid', 5200, '20240603'),
(N'Bíró Ákos', 4800, '20261214');
INSERT INTO javitasok (kerekpar_id, szerelo_id, felvetel, kesz, leiras, munkaora, alkatresz_ar) VALUES
(17, 2, '20250320', '20250325', N'defekt javítása', N'1.0', 1800),
(14, 2, '20250331', '20250410', N'bowdenek cseréje', N'2.0', 4100),
(8, 1, '20250409', '20250414', N'defekt javítása', N'0.5', 3150),
(3, 3, '20250502', '20250506', N'teljes átvizsgálás', N'2.0', 0),
(9, 2, '20250517', '20250527', N'váltó beállítása', N'1.0', 0),
(7, 2, '20250611', '20250614', N'váltó beállítása', N'1.0', 0),
(13, 1, '20250619', '20250623', N'kormány cseréje', N'1.0', 13400),
(22, 2, '20250715', '20250716', N'váltó beállítása', N'1.0', 0),
(15, 4, '20250801', '20250811', N'hidraulikus fék légtelenítése', N'2.0', 5150),
(10, 3, '20250821', '20250822', N'fékbetét cseréje', N'1.0', 4500),
(18, 2, '20250910', '20250916', N'bowdenek cseréje', N'1.5', 4100),
(16, 3, '20250921', '20250928', N'váltó beállítása', N'1.0', 0),
(1, 1, '20251007', '20251013', N'kormány cseréje', N'1.0', 12950),
(2, 1, '20251031', '20251101', N'elektromos rásegítés beszerelése', N'5.5', 149350),
(21, 3, '20251108', '20251114', N'defekt javítása', N'0.5', 2550),
(22, 2, '20251125', '20251204', N'lánc és fogaskoszorú cseréje', N'1.5', 16950),
(13, 2, '20251208', '20251210', N'váz festése', N'6.0', 18450),
(19, 2, '20251217', '20251225', N'kormány cseréje', N'1.5', 13250),
(14, 1, '20260109', '20260120', N'váz festése', N'6.0', 18450),
(10, 2, '20260204', '20260211', N'váz festése', N'6.5', 19200),
(16, 4, '20260226', '20260303', N'elektromos rásegítés beszerelése', N'6.0', 148000),
(20, 3, '20260322', '20260330', N'hátsó kerék cseréje', N'1.5', 25500),
(12, 1, '20260409', '20260418', N'fékbetét cseréje', N'1.0', 4350),
(16, 3, '20260430', '20260510', N'bowdenek cseréje', N'2.0', 3650),
(1, 1, '20260510', '20260514', N'fékbetét cseréje', N'1.0', 4650),
(8, 2, '20260523', '20260526', N'kerékcentrírozás', N'1.5', 0),
(13, 3, '20260602', '20260607', N'váz festése', N'6.5', 18750),
(11, 2, '20260626', '20260704', N'kerékcentrírozás', N'1.5', 0),
(3, 4, '20260714', '20260715', N'teljes átvizsgálás', N'2.0', 0),
(11, 4, '20260725', '20260728', N'váltó beállítása', N'1.0', 0),
(6, 1, '20260808', '20260812', N'lánc és fogaskoszorú cseréje', N'2.0', 18150),
(10, 2, '20260818', '20260823', N'hátsó kerék cseréje', N'2.0', 26550),
(19, 3, '20261202', NULL, N'fékbetét cseréje', N'1.0', 5100),
(5, 1, '20261209', NULL, N'kerékcentrírozás', N'2.0', 0),
(4, 1, '20261211', '20261215', N'váltó beállítása', N'1.0', 0),
(5, 2, '20261217', NULL, N'váz festése', N'6.0', 19200);
GO
