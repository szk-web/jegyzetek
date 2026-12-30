-- Rendelo – a(z) 5. próbavizsga adatbázisa. phpMyAdmin: Importálás, ez a fájl. Újra is futtatható: a régit törli, és elölről hozza létre.
DROP DATABASE IF EXISTS Rendelo;
CREATE DATABASE Rendelo CHARACTER SET utf8mb4 COLLATE utf8mb4_hungarian_ci;
USE Rendelo;
CREATE TABLE gazdik (
    id int AUTO_INCREMENT PRIMARY KEY,
    nev varchar(60) NOT NULL,
    telefon varchar(20),
    varos varchar(40) NOT NULL
);
CREATE TABLE allatok (
    id int AUTO_INCREMENT PRIMARY KEY,
    gazdi_id int,
    nev varchar(40) NOT NULL,
    faj varchar(20) NOT NULL,
    szuletett date,
    suly decimal(5,1) NOT NULL,
    FOREIGN KEY (gazdi_id) REFERENCES gazdik(id)
);
CREATE TABLE orvosok (
    id int AUTO_INCREMENT PRIMARY KEY,
    nev varchar(60) NOT NULL,
    szakterulet varchar(40) NOT NULL
);
CREATE TABLE vizsgalatok (
    id int AUTO_INCREMENT PRIMARY KEY,
    allat_id int,
    orvos_id int,
    nap date NOT NULL,
    ok varchar(60) NOT NULL,
    dij int NOT NULL,
    FOREIGN KEY (allat_id) REFERENCES allatok(id),
    FOREIGN KEY (orvos_id) REFERENCES orvosok(id)
);
INSERT INTO gazdik (nev, telefon, varos) VALUES
('Fekete Ádám', '30/555-0301', 'Pécs'),
('Szalai Nóra', '20/555-0302', 'Pécs'),
('Barabás Lili', '70/555-0303', 'Komló'),
('Oláh Gergely', '20/555-0304', 'Pécs'),
('Vincze Rita', NULL, 'Szigetvár'),
('Kerekes Máté', '30/555-0306', 'Pécs'),
('Bodnár Eszter', '20/555-0307', 'Komló'),
('Halász Levente', '30/555-0308', 'Mohács'),
('Somogyi Kinga', '20/555-0309', 'Pécs'),
('Pintér Dávid', '70/555-0310', 'Szigetvár'),
('Gáspár Judit', '30/555-0311', 'Mohács'),
('Dudás Bálint', NULL, 'Pécs');
INSERT INTO allatok (gazdi_id, nev, faj, szuletett, suly) VALUES
(1, 'Bodri', 'kutya', '2018-04-12', 24.5),
(1, 'Cirmos', 'macska', '2020-06-01', 4.2),
(2, 'Füles', 'nyúl', '2023-02-14', 2.1),
(3, 'Rex', 'kutya', '2015-09-30', 31.0),
(3, 'Morzsi', 'kutya', '2021-11-05', 8.4),
(4, 'Szotyi', 'papagáj', NULL, 0.1),
(5, 'Luna', 'macska', '2022-08-19', 3.8),
(6, 'Buksi', 'kutya', '2019-01-23', 18.7),
(6, 'Mici', 'macska', '2016-05-08', 5.6),
(6, 'Csipet', 'tengerimalac', '2024-10-02', 0.9),
(7, 'Tódor', 'macska', '2017-03-17', 6.3),
(8, 'Zeusz', 'kutya', '2020-12-11', 42.0),
(9, 'Pamacs', 'nyúl', '2024-04-25', 1.7),
(9, 'Maszat', 'macska', '2023-07-07', 4.9),
(10, 'Betyár', 'kutya', '2014-02-28', 27.3),
(11, 'Gizi', 'macska', '2025-06-15', 3.1),
(11, 'Dió', 'kutya', '2022-03-03', 11.8),
(12, 'Kormos', 'macska', '2021-09-09', 5.0),
(2, 'Bella', 'kutya', '2025-01-20', 14.6),
(4, 'Hópihe', 'nyúl', '2025-11-11', 1.2);
INSERT INTO orvosok (nev, szakterulet) VALUES
('Dr. Király Ágota', 'sebészet'),
('Dr. Mészáros Pál', 'belgyógyászat'),
('Dr. Hornyák Edit', 'kisemlősök'),
('Dr. Sárközi Márk', 'fogászat');
INSERT INTO vizsgalatok (allat_id, orvos_id, nap, ok, dij) VALUES
(1, 2, '2024-11-26', 'chip beültetése', 7500),
(4, 1, '2024-12-13', 'műtét', 97500),
(8, 2, '2025-01-05', 'fülgyulladás', 11400),
(2, 2, '2025-01-14', 'oltás', 10000),
(12, 2, '2025-01-23', 'kontroll', 6000),
(15, 2, '2025-02-14', 'oltás', 11000),
(5, 2, '2025-03-06', 'sántítás', 13000),
(3, 3, '2025-03-19', 'műtét', 96500),
(7, 2, '2025-04-04', 'oltás', 10500),
(9, 2, '2025-04-15', 'vérvétel', 14800),
(1, 2, '2025-04-30', 'vérvétel', 14800),
(11, 2, '2025-05-20', 'bőrkiütés', 9400),
(14, 2, '2025-06-11', 'oltás', 9500),
(17, 2, '2025-06-27', 'oltás', 10500),
(4, 4, '2025-07-19', 'fogkőeltávolítás', 24500),
(18, 2, '2025-08-01', 'bőrkiütés', 9900),
(10, 3, '2025-08-22', 'ivartalanítás', 38500),
(12, 2, '2025-09-07', 'bőrkiütés', 9400),
(8, 2, '2025-09-16', 'bőrkiütés', 9900),
(2, 2, '2025-09-29', 'oltás', 9500),
(15, 1, '2025-10-20', 'műtét', 97000),
(16, 2, '2025-11-09', 'sántítás', 13500),
(1, 1, '2025-11-29', 'műtét', 96000),
(19, 2, '2025-12-08', 'oltás', 10000),
(13, 3, '2025-12-23', 'vérvétel', 16300),
(7, 2, '2026-01-12', 'oltás', 10000),
(5, 2, '2026-02-03', 'bőrkiütés', 8900),
(4, 2, '2026-02-14', 'vérvétel', 14800),
(9, 2, '2026-02-27', 'sántítás', 13500),
(17, 2, '2026-03-21', 'oltás', 10000),
(11, 2, '2026-04-06', 'bőrkiütés', 10400),
(12, 2, '2026-04-15', 'kontroll', 6000),
(14, 1, '2026-05-03', 'műtét', 96000),
(8, 2, '2026-05-23', 'oltás', 9500),
(19, 2, '2026-06-08', 'oltás', 11000),
(16, 4, '2026-06-17', 'fogkőeltávolítás', 25000),
(3, 3, '2026-06-28', 'vérvétel', 15800),
(1, 1, '2026-07-14', 'műtét', 96500),
(15, 2, '2026-07-24', 'bőrkiütés', 10400),
(18, 2, '2026-08-14', 'oltás', 9500),
(4, 2, '2026-09-03', 'oltás', 10000),
(2, 4, '2026-09-16', 'fogkőeltávolítás', 24500),
(12, 1, '2026-10-02', 'ivartalanítás', 38500),
(7, 2, '2026-10-24', 'chip beültetése', 7500),
(17, 2, '2026-11-16', 'fülgyulladás', 10900),
(19, 2, '2026-11-25', 'bőrkiütés', 8900),
(9, 2, '2026-12-10', 'sántítás', 12500),
(5, 4, '2026-12-28', 'fogkőeltávolítás', 25500);
