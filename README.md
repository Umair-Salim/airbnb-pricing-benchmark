# Airbnb Pricing Benchmark

**Seattle · Two-bedroom entire places · January 4, 2016 · USD**

If I were pricing a two-bedroom apartment in Seattle’s 98101 ZIP code at the time of this snapshot, I’d start at **$171 a night**. That was the median asking price across 47 comparable apartments. I’d then compare the apartment’s amenities with what other hosts offered around that price.

[Open the Power BI report preview (PDF)](report/Seattle-Range.pdf) · [See the validation data](data/validation.csv)

![Power BI report showing the 98101 apartment benchmark and the thin sample for 98104](report/Seattle-Range.png)

## What the listings supported

| Seattle ZIP | Comparable apartments | Median asking price | Middle 50% of asking prices |
| --- | ---: | ---: | --- |
| **98101** | 47 | **$171.00** | **$142.50 to $237.00** |
| **98104** | 11 | Withheld | Withheld |

The middle 50% runs from the 25th to the 75th percentile. About a quarter of the listings were asking less than the lower end, and about a quarter were asking more than the upper end. In 98104, I found 11 comparable apartments. That fell short of the 15 listings I required to report a local benchmark, so I’d gather more listings in 98104 before suggesting a price there.

## How I built the benchmark

I started with 3,818 Seattle listings. There were 640 two-bedroom listings, and 639 met the benchmark rules. Each eligible row represents one entire place with a usable ZIP, a property type, and a positive asking price. I grouped eligible listings by ZIP and property type to keep the comparison local.

I compared minimums of 10, 15, and 20 listings. With a minimum of 15, the report could show a benchmark for 16 of the 73 observed segments. SQL Server computes the prices and counts. Power BI lets you select a ZIP and property type and see where a benchmark is available.

## How much could one listing change the result?

For 98101 apartments, I recalculated the benchmark 47 times, leaving out a different listing each time. The median moved by at most **$2.00** and the upper end by at most **$3.25**. For houses in 98119, which had exactly 15 comparable listings, the upper end moved by as much as **$46.25**.

That matters if you’re thinking of pricing near the top of the range. In 98119, leaving out one listing could put a proposed rate above the middle 50%. I’d check what similar homes offer at that price before using the upper end as a guide.

## How I checked the numbers

I compared the listing count, median, both endpoints, and sample status in SQL and Power BI for four selections. They covered a qualifying group, a group at exactly 15 listings, a thin sample, and a selection with zero matches. I also calculated the 98105 apartment quartiles from the 15 sorted prices and checked the figures after refreshing Power BI from SQL. [View the four reconciliation cases](data/validation.csv)

## Project files

- [Final editable Power BI report](report/AirbnbBenchmarkReport.pbix)
- [Jupyter notebook for exploration and validation](scripts/AirbnbBenchmarkingEDA.ipynb)
- [Source Listings CSV](data/source/listings.csv)
- [Staging CSV used for SQL import](data/staging/listings_raw.csv)

The CSVs contain rows from the historical listing snapshot. The notebook uses Windows authentication to connect to a local SQL Server.

## Reproduce the SQL benchmark

1. Use the included January 4, 2016 [Listings CSV](data/source/listings.csv).
2. Run [scripts/extract_listings.py](scripts/extract_listings.py) with Python to create **data/staging/listings_raw.csv**.
3. Set the bulk import path in [the SQL load script](sql/01_load_listings_raw.sql) to a location SQL Server can read and run the script.
4. Run [the clean listing view](sql/model_ListingsClean.sql), followed by [the v2 benchmark and sensitivity view](sql/model_SegmentBenchmark_v2.sql).

## Source and limits

[Inside Airbnb](https://insideairbnb.com/get-the-data/) collected the listings. The historical CSV came from [Kaggle’s Seattle Airbnb Open Data release](https://www.kaggle.com/datasets/airbnb/seattle), which Kaggle labels CC0 1.0. I cleaned and aggregated the recorded asking prices. Fee inclusion is unverified.

For a pricing decision today, I’d run the same comparison with current listings. To see what guests actually paid, I’d need booking data.

