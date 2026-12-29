"""Extract the raw benchmark fields from the verified Seattle Listings CSV."""
import csv
import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "data" / "source" / "listings.csv"
OUTPUT = ROOT / "data" / "staging" / "listings_raw.csv"
FIELDS = (
    "id", "scrape_id", "last_scraped", "market", "city", "state",
    "country_code", "zipcode", "bedrooms", "property_type", "room_type",
    "price", "cleaning_fee", "minimum_nights",
)
EXPECTED_ROWS = 3818
EXPECTED_SCRAPE_ID = "20160104002432"


def main():
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    pending = OUTPUT.with_suffix(".tmp")
    try:
        with SOURCE.open(encoding="utf-8-sig", newline="") as inp, pending.open(
            "w", encoding="utf-8", newline=""
        ) as out:
            reader = csv.DictReader(inp, strict=True)
            if not set(FIELDS).issubset(reader.fieldnames or []):
                raise ValueError("The source is missing one or more required columns.")
            writer = csv.writer(out, lineterminator="\r\n")
            writer.writerow(("source_row_number", *FIELDS))
            count = 0
            for record_number, row in enumerate(reader, start=2):
                if None in row or any(value is None for value in row.values()):
                    raise ValueError(f"Malformed CSV record {record_number}.")
                if (
                    row["scrape_id"] != EXPECTED_SCRAPE_ID
                    or row["last_scraped"] != "2016-01-04"
                    or row["market"] != "Seattle"
                ):
                    raise ValueError(f"Unexpected snapshot or market at record {record_number}.")
                writer.writerow((record_number, *(row[field] for field in FIELDS)))
                count += 1
            if count != EXPECTED_ROWS:
                raise ValueError(f"Expected {EXPECTED_ROWS} records, found {count}.")
        pending.replace(OUTPUT)
    finally:
        pending.unlink(missing_ok=True)
    print(f"Extracted {count:,} records and {len(FIELDS)} source columns.")
    print(f"Source SHA-256: {hashlib.sha256(SOURCE.read_bytes()).hexdigest()}")
    print(f"Output: {OUTPUT}")


if __name__ == "__main__":
    main()
