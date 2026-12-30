-- Konyvtar – a(z) 1. próbavizsga adatbázisa. SSMS: New Query, beillesztés, F5. Újra is futtatható: a régit törli, és elölről hozza létre.
USE master;
GO
IF DB_ID(N'Konyvtar') IS NOT NULL
BEGIN
    ALTER DATABASE Konyvtar SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Konyvtar;
END
GO
CREATE DATABASE Konyvtar;
GO
USE Konyvtar;
GO
CREATE TABLE szerzok (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(60) NOT NULL,
    orszag nvarchar(40)
);
CREATE TABLE kategoriak (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(40) NOT NULL
);
CREATE TABLE konyvek (
    id int IDENTITY(1,1) PRIMARY KEY,
    cim nvarchar(80) NOT NULL,
    szerzo_id int FOREIGN KEY REFERENCES szerzok(id),
    kategoria_id int FOREIGN KEY REFERENCES kategoriak(id),
    megjelent int,
    ar int NOT NULL,
    darab int NOT NULL
);
CREATE TABLE tagok (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(60) NOT NULL,
    varos nvarchar(40),
    szuletett date,
    belepett date NOT NULL,
    email nvarchar(80)
);
CREATE TABLE kolcsonzesek (
    id int IDENTITY(1,1) PRIMARY KEY,
    tag_id int FOREIGN KEY REFERENCES tagok(id),
    konyv_id int FOREIGN KEY REFERENCES konyvek(id),
    kivetel date NOT NULL,
    vissza date
);
INSERT INTO szerzok (nev, orszag) VALUES
(N'Jókai Mór', N'Magyarország'),
(N'Gárdonyi Géza', N'Magyarország'),
(N'Mikszáth Kálmán', N'Magyarország'),
(N'Móricz Zsigmond', N'Magyarország'),
(N'Molnár Ferenc', N'Magyarország'),
(N'Fekete István', N'Magyarország'),
(N'Rejtő Jenő', N'Magyarország'),
(N'Szabó Magda', N'Magyarország'),
(N'Kosztolányi Dezső', N'Magyarország'),
(N'George Orwell', N'Anglia'),
(N'J. R. R. Tolkien', N'Anglia'),
(N'Jane Austen', N'Anglia'),
(N'Jules Verne', N'Franciaország'),
(N'Csukás István', N'Magyarország');
INSERT INTO kategoriak (nev) VALUES
(N'Regény'),
(N'Ifjúsági'),
(N'Kaland'),
(N'Fantasy'),
(N'Szakkönyv');
INSERT INTO konyvek (cim, szerzo_id, kategoria_id, megjelent, ar, darab) VALUES
(N'Az arany ember', 1, 1, 1872, 3490, 4),
(N'A kőszívű ember fiai', 1, 1, 1869, 3990, 3),
(N'Egri csillagok', 2, 2, 1901, 2990, 6),
(N'Szent Péter esernyője', 3, 1, 1895, 2790, 2),
(N'Légy jó mindhalálig', 4, 2, 1920, 2490, 5),
(N'Rokonok', 4, 1, 1932, 2890, 2),
(N'A Pál utcai fiúk', 5, 2, 1907, 2290, 7),
(N'Vuk', 6, 2, 1965, 1990, 4),
(N'Tüskevár', 6, 2, 1957, 2690, 3),
(N'Téli berek', 6, 2, 1959, 2690, 2),
(N'A tizennégy karátos autó', 7, 3, 1940, 1890, 3),
(N'A három testőr Afrikában', 7, 3, 1940, 1850, 2),
(N'Piszkos Fred, a kapitány', 7, 3, 1940, 1790, 2),
(N'Abigél', 8, 1, 1970, 3290, 4),
(N'Az ajtó', 8, 1, 1987, 3190, 2),
(N'Édes Anna', 9, 1, 1926, 2590, 3),
(N'Pacsirta', 9, 1, 1924, 2190, 1),
('1984', 10, 1, 1949, 3450, 3),
(N'Állatfarm', 10, 1, 1945, 2450, 3),
(N'A hobbit', 11, 4, 1937, 4490, 3),
(N'Büszkeség és balítélet', 12, 1, 1813, 3250, 2),
(N'A rejtelmes sziget', 13, 3, 1874, 3690, 2),
(N'Kétévi vakáció', 13, 3, 1888, 2950, 1),
(N'Keménykalap és krumpliorr', 14, 2, 1973, 2390, 3);
INSERT INTO tagok (nev, varos, szuletett, belepett, email) VALUES
(N'Kovács Anna', N'Szeged', '19880312', '20190902', N'anna.kovacs@pelda.hu'),
(N'Szabó Péter', N'Győr', '19751130', '20180115', NULL),
(N'Tóth Eszter', N'Szeged', '19950621', '20210310', N'eszter.toth@pelda.hu'),
(N'Varga Gábor', N'Budapest', '19690208', '20171005', N'gabor.varga@pelda.hu'),
(N'Kiss Júlia', N'Debrecen', '20010917', '20220214', N'julia.kiss@pelda.hu'),
(N'Nagy László', N'Szeged', '19581201', '20160520', NULL),
(N'Horváth Réka', N'Pécs', '19990425', '20230109', N'reka.horvath@pelda.hu'),
(N'Molnár Bence', N'Szeged', '20040714', '20240903', N'bence.molnar@pelda.hu'),
(N'Balogh Katalin', N'Győr', '19820119', '20200611', N'katalin.balogh@pelda.hu'),
(N'Farkas Dániel', N'Budapest', '19900806', '20211122', NULL),
(N'Papp Zsófia', N'Debrecen', '19790503', '20190408', N'zsofia.papp@pelda.hu'),
(N'Lakatos Márk', N'Pécs', '20081028', '20250217', NULL),
(N'Simon Éva', N'Győr', '19650331', '20180827', N'eva.simon@pelda.hu'),
(N'Takács Levente', N'Szeged', '19931212', '20201230', N'levente.takacs@pelda.hu'),
(N'Juhász Nóra', N'Budapest', '19860707', '20220719', N'nora.juhasz@pelda.hu'),
(N'Oláh Tamás', N'Miskolc', '19720923', '20231002', NULL),
(N'Fehér Lilla', N'Győr', '20100215', '20250908', N'lilla.feher@pelda.hu'),
(N'Rácz Attila', N'Budapest', '19610618', '20151112', N'attila.racz@pelda.hu');
INSERT INTO kolcsonzesek (tag_id, konyv_id, kivetel, vissza) VALUES
(3, 7, '20221110', '20221220'),
(13, 22, '20221118', '20221130'),
(13, 18, '20221121', '20221231'),
(5, 7, '20221214', '20230105'),
(4, 14, '20230121', '20230224'),
(3, 20, '20230204', '20230309'),
(10, 18, '20230223', '20230318'),
(2, 20, '20230318', '20230413'),
(10, 13, '20230427', '20230523'),
(7, 1, '20230604', '20230709'),
(7, 19, '20230610', '20230706'),
(1, 22, '20230629', '20230707'),
(11, 9, '20230814', '20230915'),
(5, 4, '20230915', '20231024'),
(5, 5, '20231217', '20240114'),
(7, 18, '20240107', '20240115'),
(2, 7, '20240118', '20240226'),
(1, 18, '20240301', '20240406'),
(6, 8, '20240305', '20240314'),
(15, 18, '20240312', '20240403'),
(13, 9, '20240316', '20240323'),
(16, 14, '20240318', '20240412'),
(6, 10, '20240321', '20240408'),
(14, 20, '20240409', '20240420'),
(1, 5, '20240502', '20240604'),
(16, 7, '20240516', '20240622'),
(1, 3, '20240609', '20240704'),
(4, 5, '20240710', '20240811'),
(4, 8, '20240714', '20240729'),
(6, 3, '20240804', '20240816'),
(7, 8, '20240829', '20241005'),
(4, 16, '20240904', '20241012'),
(3, 15, '20241109', '20241125'),
(7, 3, '20241116', '20241123'),
(4, 20, '20241216', '20250116'),
(1, 24, '20250121', '20250224'),
(14, 19, '20250219', '20250308'),
(7, 7, '20250805', '20250902'),
(14, 14, '20250917', '20251017'),
(8, 12, '20250918', '20251020'),
(1, 7, '20250921', '20251017'),
(10, 3, '20251001', '20251022'),
(3, 11, '20251117', '20251128'),
(2, 2, '20251117', '20251220'),
(12, 3, '20251122', '20251207'),
(18, 7, '20260118', '20260215'),
(18, 14, '20260201', '20260305'),
(11, 7, '20260224', '20260318'),
(9, 3, '20260331', '20260412'),
(1, 20, '20260409', '20260421'),
(11, 11, '20260504', '20260610'),
(15, 1, '20261019', NULL),
(15, 3, '20261103', NULL),
(8, 15, '20261117', NULL),
(9, 21, '20261130', NULL),
(17, 20, '20261208', NULL),
(9, 24, '20261216', NULL);
GO
