-- Virágbolt, a tankönyv gyakorló adatbázisa. MySQL, MariaDB, phpMyAdmin. Újra futtatható: előbb törli a régit.
SET NAMES utf8mb4;
DROP DATABASE IF EXISTS viragbolt;
CREATE DATABASE viragbolt CHARACTER SET utf8mb4;
USE viragbolt;
CREATE TABLE kategoria (
  id    INT          NOT NULL PRIMARY KEY,
  nev   VARCHAR(50) NOT NULL UNIQUE
);
CREATE TABLE termek (
  id            INT          NOT NULL PRIMARY KEY,
  nev           VARCHAR(50) NOT NULL,
  kategoria_id  INT          NULL,
  ar            INT          NOT NULL CHECK (ar >= 0),
  keszlet       INT          NULL,
  FOREIGN KEY (kategoria_id) REFERENCES kategoria(id)
);
CREATE TABLE vevo (
  id            INT           NOT NULL PRIMARY KEY,
  nev           VARCHAR(50)  NOT NULL,
  varos         VARCHAR(50)  NOT NULL,
  email         VARCHAR(100) NULL,
  regisztralt   DATE          NOT NULL
);
CREATE TABLE rendeles (
  id        INT          NOT NULL PRIMARY KEY,
  vevo_id   INT          NOT NULL,
  datum     DATE         NOT NULL,
  allapot   VARCHAR(20) NOT NULL DEFAULT 'új',
  FOREIGN KEY (vevo_id) REFERENCES vevo(id)
);
CREATE TABLE tetel (
  rendeles_id  INT NOT NULL,
  termek_id    INT NOT NULL,
  db           INT NOT NULL,
  egysegar     INT NOT NULL,
  PRIMARY KEY (rendeles_id, termek_id),
  FOREIGN KEY (rendeles_id) REFERENCES rendeles(id),
  FOREIGN KEY (termek_id)   REFERENCES termek(id)
);
CREATE TABLE dolgozo (
  id         INT          NOT NULL PRIMARY KEY,
  nev        VARCHAR(50) NOT NULL,
  beosztas   VARCHAR(30) NOT NULL,
  fizetes    INT          NOT NULL,
  fonok_id   INT          NULL,
  FOREIGN KEY (fonok_id) REFERENCES dolgozo(id)
);
INSERT INTO kategoria (id, nev) VALUES
  (1, 'Vágott virág'), (2, 'Cserepes növény'), (3, 'Ajándék'), (4, 'Koszorú');
INSERT INTO termek (id, nev, kategoria_id, ar, keszlet) VALUES
  (1, 'Piros rózsa', 1, 990, 120),
  (2, 'Fehér rózsa', 1, 990, 60),
  (3, 'Tulipán', 1, 590, 200),
  (4, 'Orchidea', 2, 4990, 15),
  (5, 'Kaktusz', 2, 1490, 40),
  (6, 'Fikusz', 2, 6990, 8),
  (7, 'Üdvözlőkártya', 3, 450, 300),
  (8, 'Csokoládé', 3, 1890, 50),
  (9, 'Váza', 3, 3490, 0),
  (10, 'Ajándékutalvány', NULL, 5000, NULL);
INSERT INTO vevo (id, nev, varos, email, regisztralt) VALUES
  (1, 'Nagy Anna', 'Budapest', 'anna@example.com', '2026-01-15'),
  (2, 'Kiss Péter', 'Szeged', 'peter@example.com', '2026-02-03'),
  (3, 'Tóth Eszter', 'Budapest', NULL, '2026-02-20'),
  (4, 'Szabó Gábor', 'Debrecen', 'gabor@example.com', '2026-03-08'),
  (5, 'Varga Júlia', 'Győr', 'julia@example.com', '2026-05-11'),
  (6, 'Molnár Dávid', 'Szeged', NULL, '2026-09-30');
INSERT INTO rendeles (id, vevo_id, datum, allapot) VALUES
  (101, 1, '2026-02-13', 'kézbesítve'),
  (102, 2, '2026-02-14', 'kézbesítve'),
  (103, 1, '2026-03-07', 'kézbesítve'),
  (104, 3, '2026-03-08', 'törölve'),
  (105, 4, '2026-05-02', 'kézbesítve'),
  (106, 1, '2026-05-03', 'kézbesítve'),
  (107, 5, '2026-12-20', 'úton'),
  (108, 2, '2026-12-29', 'új');
INSERT INTO tetel (rendeles_id, termek_id, db, egysegar) VALUES
  (101, 1, 12, 890), (101, 7, 1, 450),
  (102, 1, 1, 990),  (102, 8, 1, 1890),
  (103, 3, 20, 590),
  (104, 4, 1, 4990),
  (105, 2, 11, 990), (105, 9, 1, 3490),
  (106, 3, 10, 590), (106, 7, 2, 450),
  (107, 5, 3, 1490), (107, 6, 1, 6990),
  (108, 1, 3, 990);
INSERT INTO dolgozo (id, nev, beosztas, fizetes, fonok_id) VALUES
  (1, 'Virág Kati', 'tulajdonos', 650000, NULL),
  (2, 'Horváth Béla', 'boltvezető', 520000, 1),
  (3, 'Fekete Lili', 'virágkötő', 410000, 2),
  (4, 'Kovács Márk', 'virágkötő', 410000, 2),
  (5, 'Bíró Tamás', 'futár', 380000, 2),
  (6, 'Juhász Nóra', 'rendszergazda', 560000, 1);

SELECT 'kategoria' AS tabla, COUNT(*) AS sorok FROM kategoria
UNION ALL SELECT 'termek', COUNT(*) FROM termek
UNION ALL SELECT 'vevo', COUNT(*) FROM vevo
UNION ALL SELECT 'rendeles', COUNT(*) FROM rendeles
UNION ALL SELECT 'tetel', COUNT(*) FROM tetel
UNION ALL SELECT 'dolgozo', COUNT(*) FROM dolgozo;      -- 4, 10, 6, 8, 13, 6
