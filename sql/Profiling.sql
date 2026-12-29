USE [AirbnbPricingBenchmark];
SET NOCOUNT ON;

DROP TABLE IF EXISTS #ListingProfile;

-- Prepare values for inspection while retaining the raw fields.
SELECT
    r.*,
    v.listing_id,
    v.zip_text,
    v.bedroom_text,
    v.price_text,
    TRY_CONVERT(int, v.bedroom_text) AS bedrooms_parsed,
    TRY_CONVERT(decimal(19, 4), p.price_number_text) AS price_parsed
INTO #ListingProfile
FROM stg.ListingsRaw AS r
CROSS APPLY (VALUES (
    NULLIF(LTRIM(RTRIM(r.id)), N''),
    NULLIF(LTRIM(RTRIM(r.zipcode)), N''),
    NULLIF(LTRIM(RTRIM(r.bedrooms)), N''),
    NULLIF(LTRIM(RTRIM(r.price)), N'')
)) AS v(listing_id, zip_text, bedroom_text, price_text)
CROSS APPLY (VALUES (
    REPLACE(
        CASE WHEN LEFT(v.price_text, 1) = N'$'
             THEN SUBSTRING(v.price_text, 2, 100)
             ELSE v.price_text
        END,
        N',', N''
    )
)) AS p(price_number_text);

-- 1. Check the listing grain.
SELECT
    '1 - Listing grain' AS check_name,
    COUNT(*) AS raw_rows,
    COUNT(listing_id) AS rows_with_id,
    COUNT(DISTINCT listing_id) AS distinct_listing_ids,
    COUNT(*) - COUNT(listing_id) AS rows_without_id,
    COUNT(listing_id) - COUNT(DISTINCT listing_id)
        AS extra_rows_for_repeated_ids
FROM #ListingProfile;

-- 2. Check whether the data spans multiple markets or snapshots.
SELECT
    '2 - Market and snapshot' AS check_name,
    market, country_code, scrape_id, last_scraped,
    COUNT(*) AS raw_rows,
    COUNT(DISTINCT listing_id) AS distinct_listing_ids
FROM #ListingProfile
GROUP BY market, country_code, scrape_id, last_scraped
ORDER BY raw_rows DESC;

-- 3. Separate repeated copies from IDs with differing staged values.
-- A "variant" is a distinct combination of the staged source fields.
;WITH variants AS (
    SELECT listing_id, id, scrape_id, last_scraped, market, city, state,
           country_code, zipcode, bedrooms, property_type, room_type,
           price, cleaning_fee, minimum_nights,
           COUNT(*) AS copies
    FROM #ListingProfile
    WHERE listing_id IS NOT NULL
    GROUP BY listing_id, id, scrape_id, last_scraped, market, city, state,
             country_code, zipcode, bedrooms, property_type, room_type,
             price, cleaning_fee, minimum_nights
)
SELECT
    '3 - Repeated listing IDs' AS check_name,
    listing_id,
    SUM(copies) AS raw_rows,
    COUNT(*) AS distinct_staged_variants,
    SUM(copies - 1) AS repeated_copies,
    CASE WHEN COUNT(*) = 1 THEN 'Same staged values'
         ELSE 'Different staged values'
    END AS finding
FROM variants
GROUP BY listing_id
HAVING SUM(copies) > 1
ORDER BY raw_rows DESC, listing_id;

-- 4. Count blanks and flag values that need inspection.
SELECT
    '4 - Missing or unexpected values' AS check_name,
    COUNT(CASE WHEN zip_text IS NULL THEN 1 END) AS missing_zip,
    COUNT(CASE WHEN zip_text IS NOT NULL AND (
        LEN(zip_text) <> 5 OR
        zip_text COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9]%'
    ) THEN 1 END) AS zip_not_five_digits,
    COUNT(CASE WHEN bedroom_text IS NULL THEN 1 END) AS missing_bedrooms,
    COUNT(CASE WHEN bedroom_text IS NOT NULL AND bedrooms_parsed IS NULL
               THEN 1 END) AS bedroom_parse_failures,
    COUNT(CASE WHEN bedrooms_parsed < 0 THEN 1 END) AS negative_bedrooms,
    COUNT(CASE WHEN bedrooms_parsed = 0 THEN 1 END) AS zero_bedrooms,
    COUNT(CASE WHEN bedrooms_parsed = 2 THEN 1 END) AS two_bedroom_rows,
    COUNT(CASE WHEN NULLIF(LTRIM(RTRIM(property_type)), N'') IS NULL
               THEN 1 END) AS missing_property_type,
    COUNT(CASE WHEN NULLIF(LTRIM(RTRIM(room_type)), N'') IS NULL
               THEN 1 END) AS missing_room_type,
    COUNT(CASE WHEN price_text IS NULL THEN 1 END) AS missing_price,
    COUNT(CASE WHEN price_text IS NOT NULL AND price_parsed IS NULL
               THEN 1 END) AS price_parse_failures,
    COUNT(CASE WHEN price_text IS NOT NULL AND LEFT(price_text, 1) <> N'$'
               THEN 1 END) AS price_without_leading_dollar,
    COUNT(CASE WHEN price_parsed <= 0 THEN 1 END) AS nonpositive_prices
FROM #ListingProfile;

-- 5. Show actual records behind ZIP, bedroom and price flags.
SELECT TOP (50)
    '5 - Format exceptions' AS check_name,
    source_row_number, listing_id, zipcode, bedrooms, price
FROM #ListingProfile
WHERE (zip_text IS NOT NULL AND (
           LEN(zip_text) <> 5 OR
           zip_text COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9]%'
       ))
   OR (bedroom_text IS NOT NULL AND bedrooms_parsed IS NULL)
   OR bedrooms_parsed < 0
   OR (price_text IS NOT NULL AND (
           price_parsed IS NULL OR LEFT(price_text, 1) <> N'$'
       ))
   OR price_parsed <= 0
ORDER BY source_row_number;

-- 6. See which property and room types are present.
SELECT
    '6 - Property and room types' AS check_name,
    property_type, room_type,
    COUNT(*) AS raw_rows,
    COUNT(CASE WHEN bedrooms_parsed = 2 THEN 1 END) AS two_bedroom_rows
FROM #ListingProfile
GROUP BY property_type, room_type
ORDER BY two_bedroom_rows DESC, raw_rows DESC, property_type, room_type;

-- 7. Inspect the positive price range across the staging table.
SELECT
    '7 - Positive price range' AS check_name,
    COUNT(*) AS rows_with_positive_price,
    MIN(price_parsed) AS lowest_price,
    MAX(price_parsed) AS highest_price
FROM #ListingProfile
WHERE price_parsed > 0;

SELECT TOP (10)
    '7b - Highest recorded prices' AS check_name,
    source_row_number, listing_id, zipcode, bedrooms,
    property_type, room_type, price, price_parsed
FROM #ListingProfile
WHERE price_parsed > 0
ORDER BY price_parsed DESC, source_row_number;


;WITH two_bedrooms AS (
    SELECT
        zip_text,
        NULLIF(LTRIM(RTRIM(property_type)), N'') AS property_type,
        room_type,
        listing_id,
        CASE
            WHEN zip_text IS NULL THEN 'Missing ZIP'
            WHEN LEN(zip_text) <> 5
              OR zip_text COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9]%'
                THEN 'ZIP format needs review'
            ELSE 'Five-digit ZIP'
        END AS zip_status
    FROM #ListingProfile
    WHERE bedrooms_parsed = 2
)
SELECT
    zip_status,
    zip_text AS zipcode,
    property_type,
    room_type,
    COUNT(DISTINCT listing_id) AS listing_count
FROM two_bedrooms
GROUP BY zip_status, zip_text, property_type, room_type
ORDER BY
    CASE
        WHEN zip_status <> 'Five-digit ZIP' OR property_type IS NULL THEN 0
        ELSE 1
    END,
    listing_count DESC,
    zipcode,
    property_type;