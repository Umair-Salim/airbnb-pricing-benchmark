# Airbnb Pricing Benchmark

A SQL Server and Power BI case study on nightly asking prices for two-bedroom entire places in Seattle. The January 4, 2016 snapshot supports a median of USD 171.00 and a middle-half range of USD 142.50 to 237.00 for 47 comparable apartments in ZIP 98101. ZIP 98104 had 11 comparables, below the 15-listing minimum for displaying a benchmark.

- [Power BI report preview](report/Seattle-Range.pdf)
- [SQL and Power BI validation examples](data/validation.csv)
- [SQL model and staging scripts](sql/)
- [Listings extraction script](scripts/)

Source: Inside Airbnb, via [Kaggle Seattle Airbnb Open Data](https://www.kaggle.com/datasets/airbnb/seattle). Kaggle labels the CSV release CC0 1.0. Listing prices were cleaned and aggregated. The figures reflect historical advertised rates. Fee inclusion is unverified.

For a local rebuild, obtain the source CSV, run the extraction script, configure the staged CSV path in the SQL load script, and run the clean listing view followed by the v2 benchmark view.
