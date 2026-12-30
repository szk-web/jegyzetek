-- Gyakorló adatbázis (a Northwind tábla- és oszlopneveivel, saját adatokkal). SSMS: megnyitás, F5. Újra is futtatható.
USE master;
GO
IF DB_ID(N'Gyakorlo') IS NOT NULL
BEGIN
    ALTER DATABASE Gyakorlo SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Gyakorlo;
END
GO
CREATE DATABASE Gyakorlo;
GO
USE Gyakorlo;
GO
CREATE TABLE Categories (
    CategoryID int IDENTITY(1,1) PRIMARY KEY,
    CategoryName nvarchar(50) NOT NULL,
    Description nvarchar(100)
);
CREATE TABLE Suppliers (
    SupplierID int IDENTITY(1,1) PRIMARY KEY,
    SupplierName nvarchar(60) NOT NULL,
    ContactName nvarchar(60),
    Address nvarchar(80),
    City nvarchar(40),
    PostalCode nvarchar(15),
    Country nvarchar(30),
    Phone nvarchar(25)
);
CREATE TABLE Products (
    ProductID int IDENTITY(1,1) PRIMARY KEY,
    ProductName nvarchar(60) NOT NULL,
    SupplierID int FOREIGN KEY REFERENCES Suppliers(SupplierID),
    CategoryID int FOREIGN KEY REFERENCES Categories(CategoryID),
    Unit nvarchar(40),
    Price decimal(10,2) NOT NULL
);
CREATE TABLE Customers (
    CustomerID int IDENTITY(1,1) PRIMARY KEY,
    CustomerName nvarchar(60) NOT NULL,
    ContactName nvarchar(60),
    Address nvarchar(80),
    City nvarchar(40),
    PostalCode nvarchar(15),
    Country nvarchar(30)
);
CREATE TABLE Employees (
    EmployeeID int IDENTITY(1,1) PRIMARY KEY,
    LastName nvarchar(40) NOT NULL,
    FirstName nvarchar(40),
    BirthDate date,
    Notes nvarchar(200)
);
CREATE TABLE Shippers (
    ShipperID int IDENTITY(1,1) PRIMARY KEY,
    ShipperName nvarchar(60) NOT NULL,
    Phone nvarchar(25)
);
CREATE TABLE Orders (
    OrderID int IDENTITY(10248,1) PRIMARY KEY,
    CustomerID int FOREIGN KEY REFERENCES Customers(CustomerID),
    EmployeeID int FOREIGN KEY REFERENCES Employees(EmployeeID),
    OrderDate date,
    ShipperID int FOREIGN KEY REFERENCES Shippers(ShipperID)
);
CREATE TABLE OrderDetails (
    OrderDetailID int IDENTITY(1,1) PRIMARY KEY,
    OrderID int FOREIGN KEY REFERENCES Orders(OrderID),
    ProductID int FOREIGN KEY REFERENCES Products(ProductID),
    Quantity int NOT NULL
);
CREATE TABLE orszagok (
    id int IDENTITY(1,1) PRIMARY KEY,
    orszag nvarchar(40) NOT NULL,
    fovaros nvarchar(40),
    terulet decimal(11,2),
    nepesseg int,
    autojel nvarchar(3)
);
INSERT INTO Categories (CategoryName, Description) VALUES
(N'Beverages', N'Italok'),
(N'Condiments', N'Fűszerek, szószok'),
(N'Confections', N'Édességek'),
(N'Dairy Products', N'Tejtermékek'),
(N'Seafood', N'Halak'),
(N'Produce', N'Zöldség, gyümölcs');
INSERT INTO Suppliers (SupplierName, ContactName, Address, City, PostalCode, Country, Phone) VALUES
(N'Teaház Kft.', N'Szűcs Ödön', N'Fő utca 12.', N'Budapest', N'1011', N'Hungary', N'+36 1 555 0101'),
(N'Alpen Käse GmbH', N'Greta Huber', N'Bergweg 4', N'Berlin', N'10115', N'Germany', N'+49 30 555 0102'),
(N'Dolce Forno', N'Paolo Neri', N'Via Verde 9', N'Roma', N'00118', N'Italy', N'+39 06 555 0103'),
(N'Nordfisk AB', N'Lars Ek', N'Hamngatan 2', N'Göteborg', N'41106', N'Sweden', N'+46 31 555 0104'),
(N'Sabor del Sur', N'Inés Mora', N'Calle Sol 21', N'Sevilla', N'41001', N'Spain', NULL);
INSERT INTO Products (ProductName, SupplierID, CategoryID, Unit, Price) VALUES
(N'Chais', 1, 1, N'10 doboz x 20 filter', 18.00),
(N'Zöld tea', 1, 1, N'24 doboz', 19.00),
(N'Málnaszörp', 1, 1, N'12 üveg', 4.50),
(N'Chiliszósz', 5, 2, N'48 üveg', 22.00),
(N'Olívaolaj', 5, 2, N'6 üveg', 38.00),
(N'Baracklekvár', 3, 2, N'12 üveg', 25.00),
(N'Csokoládé', 3, 3, N'100 tábla', 9.50),
(N'Tiramisu', 3, 3, NULL, 38.00),
(N'Camembert', 2, 4, N'15 doboz', 34.00),
(N'Vaj', 2, 4, N'20 csomag', 6.00),
(N'Füstölt lazac', 4, 5, N'12 csomag', 62.50),
(N'Hering', 4, 5, N'24 doboz', 25.00),
(N'Ajándékkosár', 3, NULL, N'1 kosár', 45.00);
INSERT INTO Customers (CustomerName, ContactName, Address, City, PostalCode, Country) VALUES
(N'Kovács Bolt', N'Kovács Éva', N'Petőfi u. 3.', N'Győr', N'9021', N'Hungary'),
(N'Napfény Kft.', N'Kiss Péter', N'Kossuth tér 1.', N'Szeged', N'6720', N'Hungary'),
(N'Berliner Markt', N'Anna Schulz', N'Hauptstr. 57', N'Berlin', N'12209', N'Germany'),
(N'Rheinhandel', N'Jonas Wolf', N'Uferweg 8', N'Köln', N'50667', N'Germany'),
(N'Stuttgarter Feinkost', N'Mia Braun', NULL, N'Stuttgart', N'70173', N'Germany'),
(N'Casa Sol', N'Lucía Vega', N'Gran Vía 14', N'Madrid', N'28013', N'Spain'),
(N'Toledo Tapas', N'Pablo Ruiz', N'Plaza Mayor 2', N'Toledo', N'45001', N'Spain'),
(N'Nordic Deli', N'Elsa Lind', N'Kungsgatan 5', N'Göteborg', N'41119', N'Sweden'),
(N'Paris Gourmet', N'Marie Petit', NULL, N'Paris', N'75001', N'France'),
(N'Roma Gusto', N'Sofia Conti', N'Via Appia 30', N'Roma', N'00179', N'Italy'),
(N'Antonio Market', N'Antonio Díaz', N'Av. Central 90', N'México D.F.', N'05023', N'Mexico'),
(N'Around the Corner', N'Thomas Hardy', N'120 Hanover Sq.', N'London', N'WA1 1DP', N'UK');
INSERT INTO Employees (LastName, FirstName, BirthDate, Notes) VALUES
(N'Nagy', N'Bela', N'19681208', N'értékesítő'),
(N'Szabó', N'Éva', N'19750219', N'értékesítési vezető'),
(N'Tóth', N'Ádám', N'19820830', N'raktáros'),
(N'Varga', N'Dóra', N'19910105', NULL);
INSERT INTO Shippers (ShipperName, Phone) VALUES
(N'Speedy Express', N'555-0191'),
(N'United Package', N'555-0192'),
(N'Federal Shipping', NULL);
INSERT INTO Orders (CustomerID, EmployeeID, OrderDate, ShipperID) VALUES
(3, 1, N'19960704', 3),
(1, 2, N'19960705', 1),
(6, 1, N'19960708', 2),
(6, 1, N'19960708', 1),
(4, 2, N'19960809', 2),
(8, 3, N'19960812', 3),
(3, 2, N'19960902', 1),
(10, 1, N'19960918', 2),
(12, 2, N'19961003', 3),
(3, 1, N'19961021', 1),
(1, 3, N'19961104', 2),
(7, 2, N'19961125', 1),
(4, 1, N'19961212', 3),
(8, 2, N'19961230', 2),
(3, 2, N'19970109', 1),
(6, 3, N'19970109', 2),
(11, 1, N'19970122', 3),
(1, 2, N'19970203', 1),
(12, 1, N'19970212', 2);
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
(N'Magyarország', N'Budapest', 93030.00, 9600, N'H'),
(N'Japán', N'Tokió', 377975.00, 124000, N'J'),
(N'Málta', N'Valletta', 316.00, 540, N'M'),
(N'Monaco', N'Monaco', 2.02, 39, N'MC'),
(N'Ausztrália', N'Canberra', 7692024.00, 26600, N'AUS'),
(N'Kína', N'Peking', 9596961.00, 1410000, N'CHN'),
(N'India', N'Újdelhi', 3287263.00, 1430000, N'IND'),
(N'Tuvalu', N'Funafuti', 26.00, 11, N'TV');
GO
