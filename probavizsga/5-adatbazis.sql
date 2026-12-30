-- Rendelo – a(z) 5. próbavizsga adatbázisa. SSMS: New Query, beillesztés, F5. Újra is futtatható: a régit törli, és elölről hozza létre.
USE master;
GO
IF DB_ID(N'Rendelo') IS NOT NULL
BEGIN
    ALTER DATABASE Rendelo SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Rendelo;
END
GO
CREATE DATABASE Rendelo;
GO
USE Rendelo;
GO
CREATE TABLE gazdik (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(60) NOT NULL,
    telefon nvarchar(20),
    varos nvarchar(40) NOT NULL
);
CREATE TABLE allatok (
    id int IDENTITY(1,1) PRIMARY KEY,
    gazdi_id int FOREIGN KEY REFERENCES gazdik(id),
    nev nvarchar(40) NOT NULL,
    faj nvarchar(20) NOT NULL,
    szuletett date,
    suly decimal(5,1) NOT NULL
);
CREATE TABLE orvosok (
    id int IDENTITY(1,1) PRIMARY KEY,
    nev nvarchar(60) NOT NULL,
    szakterulet nvarchar(40) NOT NULL
);
CREATE TABLE vizsgalatok (
    id int IDENTITY(1,1) PRIMARY KEY,
    allat_id int FOREIGN KEY REFERENCES allatok(id),
    orvos_id int FOREIGN KEY REFERENCES orvosok(id),
    nap date NOT NULL,
    ok nvarchar(60) NOT NULL,
    dij int NOT NULL
);
INSERT INTO gazdik (nev, telefon, varos) VALUES
(N'Fekete Ádám', N'30/555-0301', N'Pécs'),
(N'Szalai Nóra', N'20/555-0302', N'Pécs'),
(N'Barabás Lili', N'70/555-0303', N'Komló'),
(N'Oláh Gergely', N'20/555-0304', N'Pécs'),
(N'Vincze Rita', NULL, N'Szigetvár'),
(N'Kerekes Máté', N'30/555-0306', N'Pécs'),
(N'Bodnár Eszter', N'20/555-0307', N'Komló'),
(N'Halász Levente', N'30/555-0308', N'Mohács'),
(N'Somogyi Kinga', N'20/555-0309', N'Pécs'),
(N'Pintér Dávid', N'70/555-0310', N'Szigetvár'),
(N'Gáspár Judit', N'30/555-0311', N'Mohács'),
(N'Dudás Bálint', NULL, N'Pécs');
INSERT INTO allatok (gazdi_id, nev, faj, szuletett, suly) VALUES
(1, N'Bodri', N'kutya', '20180412', 24.5),
(1, N'Cirmos', N'macska', '20200601', 4.2),
(2, N'Füles', N'nyúl', '20230214', 2.1),
(3, N'Rex', N'kutya', '20150930', 31.0),
(3, N'Morzsi', N'kutya', '20211105', 8.4),
(4, N'Szotyi', N'papagáj', NULL, 0.1),
(5, N'Luna', N'macska', '20220819', 3.8),
(6, N'Buksi', N'kutya', '20190123', 18.7),
(6, N'Mici', N'macska', '20160508', 5.6),
(6, N'Csipet', N'tengerimalac', '20241002', 0.9),
(7, N'Tódor', N'macska', '20170317', 6.3),
(8, N'Zeusz', N'kutya', '20201211', 42.0),
(9, N'Pamacs', N'nyúl', '20240425', 1.7),
(9, N'Maszat', N'macska', '20230707', 4.9),
(10, N'Betyár', N'kutya', '20140228', 27.3),
(11, N'Gizi', N'macska', '20250615', 3.1),
(11, N'Dió', N'kutya', '20220303', 11.8),
(12, N'Kormos', N'macska', '20210909', 5.0),
(2, N'Bella', N'kutya', '20250120', 14.6),
(4, N'Hópihe', N'nyúl', '20251111', 1.2);
INSERT INTO orvosok (nev, szakterulet) VALUES
(N'Dr. Király Ágota', N'sebészet'),
(N'Dr. Mészáros Pál', N'belgyógyászat'),
(N'Dr. Hornyák Edit', N'kisemlősök'),
(N'Dr. Sárközi Márk', N'fogászat');
INSERT INTO vizsgalatok (allat_id, orvos_id, nap, ok, dij) VALUES
(1, 2, '20241126', N'chip beültetése', 7500),
(4, 1, '20241213', N'műtét', 97500),
(8, 2, '20250105', N'fülgyulladás', 11400),
(2, 2, '20250114', N'oltás', 10000),
(12, 2, '20250123', N'kontroll', 6000),
(15, 2, '20250214', N'oltás', 11000),
(5, 2, '20250306', N'sántítás', 13000),
(3, 3, '20250319', N'műtét', 96500),
(7, 2, '20250404', N'oltás', 10500),
(9, 2, '20250415', N'vérvétel', 14800),
(1, 2, '20250430', N'vérvétel', 14800),
(11, 2, '20250520', N'bőrkiütés', 9400),
(14, 2, '20250611', N'oltás', 9500),
(17, 2, '20250627', N'oltás', 10500),
(4, 4, '20250719', N'fogkőeltávolítás', 24500),
(18, 2, '20250801', N'bőrkiütés', 9900),
(10, 3, '20250822', N'ivartalanítás', 38500),
(12, 2, '20250907', N'bőrkiütés', 9400),
(8, 2, '20250916', N'bőrkiütés', 9900),
(2, 2, '20250929', N'oltás', 9500),
(15, 1, '20251020', N'műtét', 97000),
(16, 2, '20251109', N'sántítás', 13500),
(1, 1, '20251129', N'műtét', 96000),
(19, 2, '20251208', N'oltás', 10000),
(13, 3, '20251223', N'vérvétel', 16300),
(7, 2, '20260112', N'oltás', 10000),
(5, 2, '20260203', N'bőrkiütés', 8900),
(4, 2, '20260214', N'vérvétel', 14800),
(9, 2, '20260227', N'sántítás', 13500),
(17, 2, '20260321', N'oltás', 10000),
(11, 2, '20260406', N'bőrkiütés', 10400),
(12, 2, '20260415', N'kontroll', 6000),
(14, 1, '20260503', N'műtét', 96000),
(8, 2, '20260523', N'oltás', 9500),
(19, 2, '20260608', N'oltás', 11000),
(16, 4, '20260617', N'fogkőeltávolítás', 25000),
(3, 3, '20260628', N'vérvétel', 15800),
(1, 1, '20260714', N'műtét', 96500),
(15, 2, '20260724', N'bőrkiütés', 10400),
(18, 2, '20260814', N'oltás', 9500),
(4, 2, '20260903', N'oltás', 10000),
(2, 4, '20260916', N'fogkőeltávolítás', 24500),
(12, 1, '20261002', N'ivartalanítás', 38500),
(7, 2, '20261024', N'chip beültetése', 7500),
(17, 2, '20261116', N'fülgyulladás', 10900),
(19, 2, '20261125', N'bőrkiütés', 8900),
(9, 2, '20261210', N'sántítás', 12500),
(5, 4, '20261228', N'fogkőeltávolítás', 25500);
GO
