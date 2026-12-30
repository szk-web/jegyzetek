-- Szerviz – a(z) 2. próbavizsga adatbázisa. phpMyAdmin: Importálás, ez a fájl. Újra is futtatható: a régit törli, és elölről hozza létre.
DROP DATABASE IF EXISTS Szerviz;
CREATE DATABASE Szerviz CHARACTER SET utf8mb4 COLLATE utf8mb4_hungarian_ci;
USE Szerviz;
CREATE TABLE ugyfelek (
    id int AUTO_INCREMENT PRIMARY KEY,
    nev varchar(60) NOT NULL,
    telefon varchar(20),
    varos varchar(40)
);
CREATE TABLE kerekparok (
    id int AUTO_INCREMENT PRIMARY KEY,
    ugyfel_id int,
    marka varchar(30) NOT NULL,
    tipus varchar(40),
    evjarat int,
    FOREIGN KEY (ugyfel_id) REFERENCES ugyfelek(id)
);
CREATE TABLE szerelok (
    id int AUTO_INCREMENT PRIMARY KEY,
    nev varchar(60) NOT NULL,
    oradij int NOT NULL,
    belepett date
);
CREATE TABLE javitasok (
    id int AUTO_INCREMENT PRIMARY KEY,
    kerekpar_id int,
    szerelo_id int,
    felvetel date NOT NULL,
    kesz date,
    leiras varchar(80),
    munkaora decimal(4,1) NOT NULL,
    alkatresz_ar int NOT NULL,
    FOREIGN KEY (kerekpar_id) REFERENCES kerekparok(id),
    FOREIGN KEY (szerelo_id) REFERENCES szerelok(id)
);
INSERT INTO ugyfelek (nev, telefon, varos) VALUES
('Barta Zoltán', '30/555-0101', 'Eger'),
('Csonka Ágnes', '20/555-0102', 'Eger'),
('Deák Milán', NULL, 'Gyöngyös'),
('Erdős Tamara', '70/555-0104', 'Eger'),
('Fodor Imre', '30/555-0105', 'Füzesabony'),
('Gulyás Petra', '20/555-0106', 'Eger'),
('Hajdu Norbert', NULL, 'Gyöngyös'),
('Illés Kata', '30/555-0108', 'Eger'),
('Jakab Rudolf', '70/555-0109', 'Heves'),
('Kelemen Sára', '20/555-0110', 'Eger'),
('Lengyel Máté', '30/555-0111', 'Füzesabony'),
('Magyar Dorina', '30/555-0112', 'Eger'),
('Novák Ervin', NULL, 'Heves'),
('Orbán Lívia', '20/555-0114', 'Eger'),
('Pásztor Ádám', '70/555-0115', 'Gyöngyös'),
('Rózsa Vivien', '30/555-0116', 'Eger');
INSERT INTO kerekparok (ugyfel_id, marka, tipus, evjarat) VALUES
(1, 'Schwinn', 'városi', 2019),
(1, 'Merida', 'hegyi', 2021),
(2, 'Csepel', 'túra', 1998),
(3, 'Cube', 'hegyi', 2022),
(4, 'Schwinn', 'trekking', 2017),
(5, 'KTM', 'trekking', 2020),
(5, 'Schwinn', 'gyerek', 2023),
(6, 'Merida', 'országúti', 2018),
(7, 'Trek', 'országúti', 2024),
(8, 'Schwinn', 'városi', 2012),
(8, 'Cube', 'trekking', 2020),
(9, 'Csepel', 'városi', 2005),
(10, 'Merida', 'hegyi', 2016),
(10, 'KTM', 'városi', 2022),
(11, 'Cube', 'országúti', 2021),
(12, 'Schwinn', 'hegyi', 2014),
(12, 'Merida', 'trekking', 2023),
(14, 'Trek', 'városi', 2011),
(14, 'Schwinn', 'városi', 2020),
(15, 'Merida', 'városi', 2019),
(15, 'Cube', 'hegyi', 2025),
(4, 'KTM', 'hegyi', 2024);
INSERT INTO szerelok (nev, oradij, belepett) VALUES
('Bognár Attila', 6800, '2014-04-01'),
('Hegedűs Laura', 6200, '2018-09-17'),
('Sipos Gergő', 5600, '2021-03-08'),
('Török Dávid', 5200, '2024-06-03'),
('Bíró Ákos', 4800, '2026-12-14');
INSERT INTO javitasok (kerekpar_id, szerelo_id, felvetel, kesz, leiras, munkaora, alkatresz_ar) VALUES
(17, 2, '2025-03-20', '2025-03-25', 'defekt javítása', '1.0', 1800),
(14, 2, '2025-03-31', '2025-04-10', 'bowdenek cseréje', '2.0', 4100),
(8, 1, '2025-04-09', '2025-04-14', 'defekt javítása', '0.5', 3150),
(3, 3, '2025-05-02', '2025-05-06', 'teljes átvizsgálás', '2.0', 0),
(9, 2, '2025-05-17', '2025-05-27', 'váltó beállítása', '1.0', 0),
(7, 2, '2025-06-11', '2025-06-14', 'váltó beállítása', '1.0', 0),
(13, 1, '2025-06-19', '2025-06-23', 'kormány cseréje', '1.0', 13400),
(22, 2, '2025-07-15', '2025-07-16', 'váltó beállítása', '1.0', 0),
(15, 4, '2025-08-01', '2025-08-11', 'hidraulikus fék légtelenítése', '2.0', 5150),
(10, 3, '2025-08-21', '2025-08-22', 'fékbetét cseréje', '1.0', 4500),
(18, 2, '2025-09-10', '2025-09-16', 'bowdenek cseréje', '1.5', 4100),
(16, 3, '2025-09-21', '2025-09-28', 'váltó beállítása', '1.0', 0),
(1, 1, '2025-10-07', '2025-10-13', 'kormány cseréje', '1.0', 12950),
(2, 1, '2025-10-31', '2025-11-01', 'elektromos rásegítés beszerelése', '5.5', 149350),
(21, 3, '2025-11-08', '2025-11-14', 'defekt javítása', '0.5', 2550),
(22, 2, '2025-11-25', '2025-12-04', 'lánc és fogaskoszorú cseréje', '1.5', 16950),
(13, 2, '2025-12-08', '2025-12-10', 'váz festése', '6.0', 18450),
(19, 2, '2025-12-17', '2025-12-25', 'kormány cseréje', '1.5', 13250),
(14, 1, '2026-01-09', '2026-01-20', 'váz festése', '6.0', 18450),
(10, 2, '2026-02-04', '2026-02-11', 'váz festése', '6.5', 19200),
(16, 4, '2026-02-26', '2026-03-03', 'elektromos rásegítés beszerelése', '6.0', 148000),
(20, 3, '2026-03-22', '2026-03-30', 'hátsó kerék cseréje', '1.5', 25500),
(12, 1, '2026-04-09', '2026-04-18', 'fékbetét cseréje', '1.0', 4350),
(16, 3, '2026-04-30', '2026-05-10', 'bowdenek cseréje', '2.0', 3650),
(1, 1, '2026-05-10', '2026-05-14', 'fékbetét cseréje', '1.0', 4650),
(8, 2, '2026-05-23', '2026-05-26', 'kerékcentrírozás', '1.5', 0),
(13, 3, '2026-06-02', '2026-06-07', 'váz festése', '6.5', 18750),
(11, 2, '2026-06-26', '2026-07-04', 'kerékcentrírozás', '1.5', 0),
(3, 4, '2026-07-14', '2026-07-15', 'teljes átvizsgálás', '2.0', 0),
(11, 4, '2026-07-25', '2026-07-28', 'váltó beállítása', '1.0', 0),
(6, 1, '2026-08-08', '2026-08-12', 'lánc és fogaskoszorú cseréje', '2.0', 18150),
(10, 2, '2026-08-18', '2026-08-23', 'hátsó kerék cseréje', '2.0', 26550),
(19, 3, '2026-12-02', NULL, 'fékbetét cseréje', '1.0', 5100),
(5, 1, '2026-12-09', NULL, 'kerékcentrírozás', '2.0', 0),
(4, 1, '2026-12-11', '2026-12-15', 'váltó beállítása', '1.0', 0),
(5, 2, '2026-12-17', NULL, 'váz festése', '6.0', 19200);
