USE [AirbnbPricingBenchmark];
GO

CREATE OR ALTER VIEW model.SegmentBenchmark AS
WITH observed_listings AS (
    -- Keep listings that can be assigned to a report segment.
    SELECT zipcode, property_type, benchmark_status,
           advertised_nightly_price_usd
    FROM model.ListingsClean
    WHERE bedrooms = 2
      AND room_type = N'Entire home/apt'
      AND property_type IS NOT NULL
      AND LEN(zipcode) = 5
      AND zipcode COLLATE Latin1_General_100_BIN2 NOT LIKE N'%[^0-9]%'
),
segment_counts AS (
    SELECT zipcode, property_type,
           COUNT(CASE WHEN benchmark_status = 'eligible' THEN 1 END)
               AS comp_count,
           15 AS minimum_comps
    FROM observed_listings
    GROUP BY zipcode, property_type
),
qualifying_prices AS (
    -- Calculate quartiles only for groups that meet the minimum.
    SELECT DISTINCT
        l.zipcode,
        l.property_type,
        PERCENTILE_CONT(0.25) WITHIN GROUP (
            ORDER BY l.advertised_nightly_price_usd
        ) OVER (PARTITION BY l.zipcode, l.property_type) AS p25,
        PERCENTILE_CONT(0.50) WITHIN GROUP (
            ORDER BY l.advertised_nightly_price_usd
        ) OVER (PARTITION BY l.zipcode, l.property_type) AS median,
        PERCENTILE_CONT(0.75) WITHIN GROUP (
            ORDER BY l.advertised_nightly_price_usd
        ) OVER (PARTITION BY l.zipcode, l.property_type) AS p75
    FROM observed_listings AS l
    INNER JOIN segment_counts AS s
        ON l.zipcode = s.zipcode
       AND l.property_type = s.property_type
    WHERE l.benchmark_status = 'eligible'
      AND s.comp_count >= s.minimum_comps
)
SELECT
    N'Seattle' AS market,
    CONVERT(date, '20160104', 112) AS snapshot_date,
    s.zipcode,
    s.property_type,
    s.comp_count,
    s.minimum_comps,
    CASE
        WHEN s.comp_count = 0 THEN 'No eligible comps'
        WHEN s.comp_count < s.minimum_comps THEN 'Thin sample'
        ELSE 'Benchmark available'
    END AS sample_status,
    CAST(p.p25 AS decimal(19, 4)) AS p25,
    CAST(p.median AS decimal(19, 4)) AS median,
    CAST(p.p75 AS decimal(19, 4)) AS p75
FROM segment_counts AS s
LEFT JOIN qualifying_prices AS p
    ON s.zipcode = p.zipcode
   AND s.property_type = p.property_type;
GO

-- Check the overall coverage against the notebook.
SELECT
    COUNT(*) AS observed_segments,
    SUM(comp_count) AS eligible_comps,
    COUNT(CASE WHEN sample_status = 'Benchmark available' THEN 1 END)
        AS qualifying_segments,
    COUNT(CASE WHEN sample_status = 'Thin sample' THEN 1 END)
        AS thin_segments,
    COUNT(CASE WHEN sample_status = 'No eligible comps' THEN 1 END)
        AS zero_eligible_segments
FROM model.SegmentBenchmark;

-- Check the two rows we plan to show side by side.
SELECT zipcode, property_type, comp_count, minimum_comps,
       sample_status, p25, median, p75
FROM model.SegmentBenchmark
WHERE property_type = N'Apartment'
  AND zipcode IN (N'98101', N'98104')
ORDER BY zipcode;