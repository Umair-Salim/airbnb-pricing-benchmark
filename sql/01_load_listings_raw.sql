-- Run the whole script in SSMS against your local SQL Server.
USE [master];
GO
IF DB_ID(N'AirbnbPricingBenchmark') IS NULL
    EXEC (N'CREATE DATABASE [AirbnbPricingBenchmark];');
GO
USE [AirbnbPricingBenchmark];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    IF SCHEMA_ID(N'stg') IS NULL
        EXEC (N'CREATE SCHEMA [stg];');

    IF OBJECT_ID(N'stg.ListingsRaw', N'U') IS NULL
    BEGIN
        CREATE TABLE stg.ListingsRaw (
            source_row_number int NOT NULL PRIMARY KEY,
            [id] nvarchar(100) NULL,
            scrape_id nvarchar(100) NULL,
            last_scraped nvarchar(100) NULL,
            market nvarchar(200) NULL,
            city nvarchar(200) NULL,
            [state] nvarchar(100) NULL,
            country_code nvarchar(100) NULL,
            zipcode nvarchar(100) NULL,
            bedrooms nvarchar(100) NULL,
            property_type nvarchar(200) NULL,
            room_type nvarchar(200) NULL,
            price nvarchar(100) NULL,
            cleaning_fee nvarchar(100) NULL,
            minimum_nights nvarchar(100) NULL
        );
    END;

    IF EXISTS (SELECT 1 FROM stg.ListingsRaw WITH (TABLOCKX, HOLDLOCK))
        THROW 50001, 'ListingsRaw already has data. Review it before attempting another load.', 1;

    BULK INSERT stg.ListingsRaw
    FROM 'D:\Airbnb Pricing Benchmark\data\staging\listings_raw.csv'
    WITH (
        FORMAT = 'CSV',
        CODEPAGE = '65001',
        FIRSTROW = 2,
        FIELDQUOTE = '"',
        FIELDTERMINATOR = ',',
        ROWTERMINATOR = '\n',
        MAXERRORS = 0,
        KEEPNULLS,
        TABLOCK
    );

    IF (SELECT COUNT_BIG(*) FROM stg.ListingsRaw) <> 3818
       OR (SELECT MIN(source_row_number) FROM stg.ListingsRaw) <> 2
       OR (SELECT MAX(source_row_number) FROM stg.ListingsRaw) <> 3819
        THROW 50002, 'Record reconciliation failed. The load has been rolled back.', 1;

    IF EXISTS (
        SELECT 1
        FROM stg.ListingsRaw
        WHERE ISNULL(scrape_id, N'') <> N'20160104002432'
           OR ISNULL(last_scraped, N'') <> N'2016-01-04'
           OR ISNULL(market, N'') <> N'Seattle'
    )
        THROW 50003, 'The loaded market or snapshot did not match the verified source.', 1;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

SELECT COUNT_BIG(*) AS loaded_rows,
       MIN(source_row_number) AS first_source_record,
       MAX(source_row_number) AS last_source_record
FROM stg.ListingsRaw;

SELECT TOP (8) source_row_number, id, zipcode, bedrooms, property_type,
       room_type, price, cleaning_fee, minimum_nights
FROM stg.ListingsRaw
ORDER BY source_row_number;
