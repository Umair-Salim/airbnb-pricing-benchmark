-- Session 3 | Seattle Airbnb benchmark with leave-one-out sensitivity
-- Run in SSMS after model.ListingsClean. Replaces the segment view only.
-- Original benchmark script: model_SegmentBenchmark.sql
-- Grain: one row per ZIP and property type in this Seattle snapshot.
-- Eligibility assumes one row per listing ID, as checked in Session 1.
-- A 15-listing group has 15 diagnostic trials of 14 listings each.
-- Trials never replace published prices. Each largest shift is independent.
USE [AirbnbPricingBenchmark];
GO

CREATE OR ALTER VIEW model.SegmentBenchmark AS
WITH observed_listings AS (
    -- Keep listings that can be assigned to a report segment.
    SELECT listing_id, zipcode, property_type, benchmark_status,
           advertised_nightly_price_usd AS price,
           COUNT(CASE WHEN benchmark_status = 'eligible' THEN 1 END)
               OVER (PARTITION BY zipcode, property_type) AS comp_count,
           15 AS minimum_comps
    FROM model.ListingsClean
    WHERE bedrooms = 2
      AND room_type = N'Entire home/apt'
      AND property_type IS NOT NULL
      AND LEN(zipcode) = 5
      AND zipcode COLLATE Latin1_General_100_BIN2 NOT LIKE N'%[^0-9]%'
),
segment_counts AS (
    SELECT DISTINCT zipcode, property_type, comp_count, minimum_comps
    FROM observed_listings
),
qualifying_prices AS (
    -- Keep each eligible listing and attach the three full-segment prices.
    SELECT zipcode, property_type, listing_id, price,
        PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY price)
            OVER (PARTITION BY zipcode, property_type) AS p25,
        PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY price)
            OVER (PARTITION BY zipcode, property_type) AS median,
        PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY price)
            OVER (PARTITION BY zipcode, property_type) AS p75
    FROM observed_listings
    WHERE benchmark_status = 'eligible' AND comp_count >= minimum_comps
),
trials AS (
    -- One trial per omitted listing, even when multiple listings share a price.
    SELECT DISTINCT
        omit.zipcode, omit.property_type, omit.listing_id,
        omit.p25, omit.median, omit.p75,
        PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY kept.price)
            OVER (PARTITION BY omit.zipcode, omit.property_type, omit.listing_id) AS trial_p25,
        PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY kept.price)
            OVER (PARTITION BY omit.zipcode, omit.property_type, omit.listing_id) AS trial_median,
        PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY kept.price)
            OVER (PARTITION BY omit.zipcode, omit.property_type, omit.listing_id) AS trial_p75
    FROM qualifying_prices AS omit
    JOIN observed_listings AS kept
      ON kept.zipcode = omit.zipcode
     AND kept.property_type = omit.property_type
     AND kept.benchmark_status = 'eligible'
     AND kept.listing_id <> omit.listing_id
),
sensitivity AS (
    SELECT t.zipcode, t.property_type, t.p25, t.median, t.p75,
        COUNT(*) AS trial_count,
        MIN(t.trial_p25) AS min_trial_p25,
        MAX(t.trial_p25) AS max_trial_p25,
        MAX(ABS(t.trial_p25 - t.p25)) AS max_p25_shift,
        MIN(t.trial_median) AS min_trial_median,
        MAX(t.trial_median) AS max_trial_median,
        MAX(ABS(t.trial_median - t.median)) AS max_median_shift,
        MIN(t.trial_p75) AS min_trial_p75,
        MAX(t.trial_p75) AS max_trial_p75,
        MAX(ABS(t.trial_p75 - t.p75)) AS max_p75_shift
    FROM trials AS t
    GROUP BY t.zipcode, t.property_type, t.p25, t.median, t.p75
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
    CAST(x.p25 AS decimal(19, 4)) AS p25,
    CAST(x.median AS decimal(19, 4)) AS median,
    CAST(x.p75 AS decimal(19, 4)) AS p75,
    x.trial_count,
    CAST(x.min_trial_p25 AS decimal(19, 4)) AS min_trial_p25,
    CAST(x.max_trial_p25 AS decimal(19, 4)) AS max_trial_p25,
    CAST(x.max_p25_shift AS decimal(19, 4)) AS max_p25_shift,
    CAST(x.min_trial_median AS decimal(19, 4)) AS min_trial_median,
    CAST(x.max_trial_median AS decimal(19, 4)) AS max_trial_median,
    CAST(x.max_median_shift AS decimal(19, 4)) AS max_median_shift,
    CAST(x.min_trial_p75 AS decimal(19, 4)) AS min_trial_p75,
    CAST(x.max_trial_p75 AS decimal(19, 4)) AS max_trial_p75,
    CAST(x.max_p75_shift AS decimal(19, 4)) AS max_p75_shift
FROM segment_counts AS s
LEFT JOIN sensitivity AS x
    ON s.zipcode = x.zipcode
   AND s.property_type = x.property_type;
GO

-- Check 1. Expect 73, 639, 16, 57, 411, 0.
SELECT COUNT(*) AS segments,
       SUM(comp_count) AS eligible_comps,
       COUNT(CASE WHEN sample_status = 'Benchmark available' THEN 1 END) AS qualifying,
       COUNT(CASE WHEN sample_status = 'Thin sample' THEN 1 END) AS thin,
       SUM(trial_count) AS trials,
       COUNT(CASE
           WHEN comp_count >= minimum_comps AND
               (trial_count IS NULL OR trial_count <> comp_count
                OR p25 IS NULL OR median IS NULL OR p75 IS NULL
                OR max_p25_shift IS NULL OR max_median_shift IS NULL OR max_p75_shift IS NULL
                OR min_trial_p25 IS NULL OR min_trial_median IS NULL OR min_trial_p75 IS NULL
                OR max_trial_p25 IS NULL OR max_trial_median IS NULL OR max_trial_p75 IS NULL)
             THEN 1
           WHEN comp_count < minimum_comps AND
               (trial_count IS NOT NULL OR COALESCE(p25, median, p75,
                  min_trial_p25, max_trial_p25, max_p25_shift,
                  min_trial_median, max_trial_median, max_median_shift,
                  min_trial_p75, max_trial_p75, max_p75_shift) IS NOT NULL)
             THEN 1 END) AS unexpected_rows
FROM model.SegmentBenchmark;

-- Check 2. Compare the headline, thin, lower-end, median and upper-end cases.
SELECT zipcode, property_type, comp_count, trial_count, p25, median, p75,
       max_p25_shift, max_median_shift, max_p75_shift
FROM model.SegmentBenchmark
WHERE (property_type = N'Apartment' AND zipcode IN (N'98101', N'98104', N'98121'))
   OR (property_type = N'House' AND zipcode IN (N'98107', N'98119'))
ORDER BY property_type, zipcode;
GO
