#!/usr/bin/env python3
"""Validate one PULSE75 OHLC CSV exported by MT5."""

from __future__ import annotations

import argparse
import csv
import json
import math
import sys
from datetime import datetime
from pathlib import Path

FIELDS = ["symbol", "timeframe", "timestamp_epoch", "timestamp_server", "open",
          "high", "low", "close", "tick_volume", "spread", "real_volume"]
PERIOD_SECONDS = {"PERIOD_M1": 60, "PERIOD_M15": 900, "PERIOD_H1": 3600,
                  "PERIOD_H4": 14400, "PERIOD_D1": 86400, "PERIOD_W1": 604800}


def validate(path: Path) -> dict:
    result = {"file": str(path), "rows": 0, "errors": [], "duplicate_timestamps": 0,
              "ordering_violations": 0, "malformed_records": 0, "candidate_gaps": 0,
              "first_timestamp_epoch": None, "last_timestamp_epoch": None,
              "symbol": None, "timeframe": None}
    try:
        with path.open("r", newline="", encoding="utf-8-sig") as stream:
            reader = csv.DictReader(stream)
            if reader.fieldnames != FIELDS:
                result["errors"].append(f"header mismatch: expected {FIELDS!r}, got {reader.fieldnames!r}")
                result["valid"] = False
                return result
            previous, seen = None, set()
            for line_number, row in enumerate(reader, start=2):
                result["rows"] += 1
                try:
                    if None in row or any(row[name] is None for name in FIELDS):
                        raise ValueError("wrong number of columns")
                    symbol, timeframe = row["symbol"], row["timeframe"]
                    if not symbol or timeframe not in PERIOD_SECONDS:
                        raise ValueError("empty symbol or unsupported timeframe")
                    if result["symbol"] is None:
                        result["symbol"], result["timeframe"] = symbol, timeframe
                    if (symbol, timeframe) != (result["symbol"], result["timeframe"]):
                        raise ValueError("symbol/timeframe changes within file")
                    epoch = int(row["timestamp_epoch"])
                    if epoch <= 0:
                        raise ValueError("timestamp_epoch must be positive")
                    datetime.strptime(row["timestamp_server"], "%Y.%m.%d %H:%M:%S")
                    prices = {key: float(row[key]) for key in ("open", "high", "low", "close")}
                    if not all(math.isfinite(value) and value > 0 for value in prices.values()):
                        raise ValueError("prices must be finite and positive")
                    if (prices["high"] < max(prices["open"], prices["close"])
                            or prices["low"] > min(prices["open"], prices["close"])
                            or prices["high"] < prices["low"]):
                        raise ValueError("OHLC invariant failed")
                    for key in ("tick_volume", "spread", "real_volume"):
                        if int(row[key]) < 0:
                            raise ValueError(f"{key} must be nonnegative")
                    if epoch in seen:
                        result["duplicate_timestamps"] += 1
                    seen.add(epoch)
                    if previous is not None:
                        if epoch <= previous:
                            result["ordering_violations"] += 1
                        elif epoch - previous > PERIOD_SECONDS[timeframe]:
                            # Candidate only: the validator does not infer closures or market hours.
                            result["candidate_gaps"] += 1
                    if result["first_timestamp_epoch"] is None:
                        result["first_timestamp_epoch"] = epoch
                    result["last_timestamp_epoch"] = epoch
                    previous = epoch
                except (ValueError, TypeError, OverflowError) as error:
                    result["malformed_records"] += 1
                    result["errors"].append(f"line {line_number}: {error}")
    except (OSError, UnicodeError, csv.Error) as error:
        result["errors"].append(f"unable to read CSV: {error}")
    result["valid"] = (not result["errors"] and result["rows"] > 0
                        and result["duplicate_timestamps"] == 0
                        and result["ordering_violations"] == 0)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv_file", type=Path, help="one timeframe CSV from the MT5 exporter")
    result = validate(parser.parse_args().csv_file)
    print(json.dumps(result, indent=2))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
