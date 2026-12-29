USE [AirbnbPricingBenchmark];
GO

IF SCHEMA_ID(N'model') IS NULL
    EXEC(N'CREATE SCHEMA model;');
GO

CREATE OR ALTER VIEW model.ListingsClean AS
WITH cleaned AS (
    SELECT
        source_row_number,
        NULLIF(TRIM(id), N'') AS listing_id,
        market,
        TRY_CONVERT(date, last_scraped, 23) AS snapshot_date,
        NULLIF(TRIM(zipcode), N'') AS zipcode,
        TRY_CONVERT(int, NULLIF(TRIM(bedrooms), N'')) AS bedrooms,
        NULLIF(TRIM(property_type), N'') AS property_type,
        NULLIF(TRIM(room_type), N'') AS room_type,
        TRY_CONVERT(decimal(19, 4),
            REPLACE(REPLACE(NULLIF(TRIM(price), N''), N'$', N''), N',', N'')
        ) AS advertised_nightly_price_usd
    FROM stg.ListingsRaw
    WHERE market = N'Seattle'
      AND scrape_id = N'20160104002432'
      AND last_scraped = N'2016-01-04'
)
SELECT *,
    CASE
        WHEN listing_id IS NULL THEN 'missing_listing_id'
        WHEN bedrooms IS NULL THEN 'missing_or_invalid_bedrooms'
        WHEN bedrooms <> 2 THEN 'outside_two_bedroom_scope'
        WHEN zipcode IS NULL THEN 'missing_zip'
        WHEN LEN(zipcode) <> 5
          OR zipcode COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9]%'
            THEN 'invalid_zip_format'
        WHEN property_type IS NULL THEN 'missing_property_type'
        WHEN room_type IS NULL OR room_type <> N'Entire home/apt'
            THEN 'outside_entire_place_scope'
        WHEN advertised_nightly_price_usd IS NULL
          OR advertised_nightly_price_usd <= 0
            THEN 'missing_or_invalid_price'
        ELSE 'eligible'
    END AS benchmark_status
FROM cleaned;
GO

-- Confirm that the view matches the notebook counts.
SELECT
    COUNT(*) AS listing_rows,
    COUNT(DISTINCT listing_id) AS distinct_listings,
    COUNT(CASE WHEN bedrooms = 2 THEN 1 END) AS two_bedroom_listings,
    COUNT(CASE WHEN benchmark_status = 'eligible' THEN 1 END)
        AS eligible_comparables
FROM model.ListingsClean;

-- Explain the gap between two-bedroom listings and eligible comps.
SELECT listing_id, zipcode, property_type, benchmark_status
FROM model.ListingsClean
WHERE bedrooms = 2 AND benchmark_status <> 'eligible';