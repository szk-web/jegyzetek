-- Gyakorló adatbázis MySQL-re és MariaDB-re. phpMyAdmin: Importálás, ez a fájl. Újra is futtatható.
DROP DATABASE IF EXISTS Gyakorlo;
CREATE DATABASE Gyakorlo CHARACTER SET utf8mb4 COLLATE utf8mb4_hungarian_ci;
USE Gyakorlo;
CREATE TABLE Categories (
    CategoryID int AUTO_INCREMENT PRIMARY KEY,
    CategoryName varchar(50) NOT NULL,
    Description varchar(100)
);
CREATE TABLE Suppliers (
    SupplierID int AUTO_INCREMENT PRIMARY KEY,
    SupplierName varchar(60) NOT NULL,
    ContactName varchar(60),
    Address varchar(80),
    City varchar(40),
    PostalCode varchar(15),
    Country varchar(30),
    Phone varchar(25)
);
CREATE TABLE Products (
    ProductID int AUTO_INCREMENT PRIMARY KEY,
    ProductName varchar(60) NOT NULL,
    SupplierID int,
    CategoryID int,
    Unit varchar(40),
    Price decimal(10,2) NOT NULL,
    FOREIGN KEY (SupplierID) REFERENCES Suppliers(SupplierID),
    FOREIGN KEY (CategoryID) REFERENCES Categories(CategoryID)
);
CREATE TABLE Customers (
    CustomerID int AUTO_INCREMENT PRIMARY KEY,
    CustomerName varchar(60) NOT NULL,
    ContactName varchar(60),
    Address varchar(80),
    City varchar(40),
    PostalCode varchar(15),
    Country varchar(30)
);
CREATE TABLE Employees (
    EmployeeID int AUTO_INCREMENT PRIMARY KEY,
    LastName varchar(40) NOT NULL,
    FirstName varchar(40),
    BirthDate date,
    Notes varchar(200)
);
CREATE TABLE Shippers (
    ShipperID int AUTO_INCREMENT PRIMARY KEY,
    ShipperName varchar(60) NOT NULL,
    Phone varchar(25)
);
CREATE TABLE Orders (
    OrderID int AUTO_INCREMENT PRIMARY KEY,
    CustomerID int,
    EmployeeID int,
    OrderDate date,
    ShipperID int,
    FOREIGN KEY (CustomerID) REFERENCES Customers(CustomerID),
    FOREIGN KEY (EmployeeID) REFERENCES Employees(EmployeeID),
    FOREIGN KEY (ShipperID) REFERENCES Shippers(ShipperID)
) AUTO_INCREMENT = 10248;
CREATE TABLE OrderDetails (
    OrderDetailID int AUTO_INCREMENT PRIMARY KEY,
    OrderID int,
    ProductID int,
    Quantity int NOT NULL,
    FOREIGN KEY (OrderID) REFERENCES Orders(OrderID),
    FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);
CREATE TABLE orszagok (
    id int AUTO_INCREMENT PRIMARY KEY,
    orszag varchar(40) NOT NULL,
    fovaros varchar(40),
    terulet decimal(11,2),
    nepesseg int,
    autojel varchar(3)
);
INSERT INTO Categories (CategoryName, Description) VALUES
('Beverages', 'Italok'),
('Condiments', 'Fűszerek, szószok'),
('Confections', 'Édességek'),
('Dairy Products', 'Tejtermékek'),
('Seafood', 'Halak'),
('Produce', 'Zöldség, gyümölcs');
INSERT INTO Suppliers (SupplierName, ContactName, Address, City, PostalCode, Country, Phone) VALUES
('Teaház Kft.', 'Szűcs Ödön', 'Fő utca 12.', 'Budapest', '1011', 'Hungary', '+36 1 555 0101'),
('Alpen Käse GmbH', 'Greta Huber', 'Bergweg 4', 'Berlin', '10115', 'Germany', '+49 30 555 0102'),
('Dolce Forno', 'Paolo Neri', 'Via Verde 9', 'Roma', '00118', 'Italy', '+39 06 555 0103'),
('Nordfisk AB', 'Lars Ek', 'Hamngatan 2', 'Göteborg', '41106', 'Sweden', '+46 31 555 0104'),
('Sabor del Sur', 'Inés Mora', 'Calle Sol 21', 'Sevilla', '41001', 'Spain', NULL);
INSERT INTO Products (ProductName, SupplierID, CategoryID, Unit, Price) VALUES
('Chais', 1, 1, '10 doboz x 20 filter', 18.00),
('Zöld tea', 1, 1, '24 doboz', 19.00),
('Málnaszörp', 1, 1, '12 üveg', 4.50),
('Chiliszósz', 5, 2, '48 üveg', 22.00),
('Olívaolaj', 5, 2, '6 üveg', 38.00),
('Baracklekvár', 3, 2, '12 üveg', 25.00),
('Csokoládé', 3, 3, '100 tábla', 9.50),
('Tiramisu', 3, 3, NULL, 38.00),
('Camembert', 2, 4, '15 doboz', 34.00),
('Vaj', 2, 4, '20 csomag', 6.00),
('Füstölt lazac', 4, 5, '12 csomag', 62.50),
('Hering', 4, 5, '24 doboz', 25.00),
('Ajándékkosár', 3, NULL, '1 kosár', 45.00);
INSERT INTO Customers (CustomerName, ContactName, Address, City, PostalCode, Country) VALUES
('Kovács Bolt', 'Kovács Éva', 'Petőfi u. 3.', 'Győr', '9021', 'Hungary'),
('Napfény Kft.', 'Kiss Péter', 'Kossuth tér 1.', 'Szeged', '6720', 'Hungary'),
('Berliner Markt', 'Anna Schulz', 'Hauptstr. 57', 'Berlin', '12209', 'Germany'),
('Rheinhandel', 'Jonas Wolf', 'Uferweg 8', 'Köln', '50667', 'Germany'),
('Stuttgarter Feinkost', 'Mia Braun', NULL, 'Stuttgart', '70173', 'Germany'),
('Casa Sol', 'Lucía Vega', 'Gran Vía 14', 'Madrid', '28013', 'Spain'),
('Toledo Tapas', 'Pablo Ruiz', 'Plaza Mayor 2', 'Toledo', '45001', 'Spain'),
('Nordic Deli', 'Elsa Lind', 'Kungsgatan 5', 'Göteborg', '41119', 'Sweden'),
('Paris Gourmet', 'Marie Petit', NULL, 'Paris', '75001', 'France'),
('Roma Gusto', 'Sofia Conti', 'Via Appia 30', 'Roma', '00179', 'Italy'),
('Antonio Market', 'Antonio Díaz', 'Av. Central 90', 'México D.F.', '05023', 'Mexico'),
('Around the Corner', 'Thomas Hardy', '120 Hanover Sq.', 'London', 'WA1 1DP', 'UK');
INSERT INTO Employees (LastName, FirstName, BirthDate, Notes) VALUES
('Nagy', 'Bela', '19681208', 'értékesítő'),
('Szabó', 'Éva', '19750219', 'értékesítési vezető'),
('Tóth', 'Ádám', '19820830', 'raktáros'),
('Varga', 'Dóra', '19910105', NULL);
INSERT INTO Shippers (ShipperName, Phone) VALUES
('Speedy Express', '555-0191'),
('United Package', '555-0192'),
('Federal Shipping', NULL);
INSERT INTO Orders (CustomerID, EmployeeID, OrderDate, ShipperID) VALUES
(3, 1, '19960704', 3),
(1, 2, '19960705', 1),
(6, 1, '19960708', 2),
(6, 1, '19960708', 1),
(4, 2, '19960809', 2),
(8, 3, '19960812', 3),
(3, 2, '19960902', 1),
(10, 1, '19960918', 2),
(12, 2, '19961003', 3),
(3, 1, '19961021', 1),
(1, 3, '19961104', 2),
(7, 2, '19961125', 1),
(4, 1, '19961212', 3),
(8, 2, '19961230', 2),
(3, 2, '19970109', 1),
(6, 3, '19970109', 2),
(11, 1, '19970122', 3),
(1, 2, '19970203', 1),
(12, 1, '19970212', 2);
INSERT INTO OrderDetails (OrderID, ProductID, Quantity) VALUES
(10248, 9, 12),
(10248, 1, 10),
(10248, 11, 5),
(10249, 2, 9),
(10249, 7, 40),
(10250, 5, 6),
(10250, 12, 15),
(10251, 7, 20),
(10252, 8, 4),
(10252, 10, 25),
(10253, 11, 3),
(10253, 12, 30),
(10254, 1, 45),
(10254, 3, 21),
(10255, 8, 16),
(10255, 6, 10),
(10256, 1, 60),
(10256, 5, 2),
(10257, 9, 30),
(10257, 7, 12),
(10258, 2, 18),
(10259, 5, 10),
(10259, 4, 8),
(10260, 10, 50),
(10260, 11, 1),
(10261, 12, 12),
(10262, 11, 10),
(10262, 1, 5),
(10263, 3, 36),
(10263, 6, 7),
(10264, 9, 9),
(10265, 7, 25),
(10265, 2, 14),
(10266, 8, 20),
(10266, 5, 5);
INSERT INTO orszagok (orszag, fovaros, terulet, nepesseg, autojel) VALUES
('Magyarország', 'Budapest', 93030.00, 9600, 'H'),
('Japán', 'Tokió', 377975.00, 124000, 'J'),
('Málta', 'Valletta', 316.00, 540, 'M'),
('Monaco', 'Monaco', 2.02, 39, 'MC'),
('Ausztrália', 'Canberra', 7692024.00, 26600, 'AUS'),
('Kína', 'Peking', 9596961.00, 1410000, 'CHN'),
('India', 'Újdelhi', 3287263.00, 1430000, 'IND'),
('Tuvalu', 'Funafuti', 26.00, 11, 'TV');
