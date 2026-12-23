#!/usr/bin/env python3
"""Validate one PULSE75 OHLC CSV exported by MT5."""

from __future__ import annotations

import argparse
import calendar
import csv
import json
import math
import re
import sys
from datetime import datetime
from pathlib import Path

FIELDS = ["symbol", "timeframe", "timestamp_epoch", "timestamp_server", "open",
          "high", "low", "close", "tick_volume", "spread", "real_volume"]
PERIOD_SECONDS = {"PERIOD_M1": 60, "PERIOD_M15": 900, "PERIOD_H1": 3600,
                  "PERIOD_H4": 14400, "PERIOD_D1": 86400, "PERIOD_W1": 604800}


def read_metadata(path: Path) -> tuple[dict, list[str]]:
    values, errors = {}, []
    try:
        with path.open("r", newline="", encoding="utf-8-sig") as stream:
            reader = csv.reader(stream)
            if next(reader, None) != ["section", "key", "value"]:
                return {}, ["metadata header mismatch"]
            for line_number, row in enumerate(reader, start=2):
                if len(row) != 3:
                    errors.append(f"metadata line {line_number}: expected 3 columns")
                    continue
                key = (row[0], row[1])
                if key in values:
                    errors.append(f"metadata line {line_number}: duplicate key {key!r}")
                    continue
                values[key] = row[2]
    except (OSError, UnicodeError, csv.Error) as error:
        errors.append(f"unable to read metadata: {error}")
    return values, errors


def default_metadata_path(path: Path) -> Path | None:
    match = re.match(r"^(.*)_PERIOD_(?:W1|D1|H4|H1|M15|M1)\.csv$", path.name)
    if match:
        candidate = path.with_name(match.group(1) + "_metadata.csv")
        if candidate.is_file():
            return candidate
    candidates = list(path.parent.glob("*_metadata.csv"))
    return candidates[0] if len(candidates) == 1 else None


def validate(path: Path, metadata_path: Path | None = None) -> dict:
    if metadata_path is None:
        metadata_path = default_metadata_path(path)
    metadata, metadata_errors = read_metadata(metadata_path) if metadata_path else ({}, [])
    result = {"file": str(path), "rows": 0, "errors": [], "duplicate_timestamps": 0,
              "ordering_violations": 0, "malformed_records": 0, "candidate_gaps": 0,
              "epoch_text_mismatches": 0,
              "first_timestamp_epoch": None, "last_timestamp_epoch": None,
              "first_timestamp_server": None, "last_timestamp_server": None,
              "timeframe_seconds": None, "timezone_conversion": "metadata unavailable",
              "dataset_boundary_assessment": "metadata unavailable; completeness not established",
              "retrieval_status": None, "retrieval_complete": None,
              "historical_coverage_established": False, "boundary_scope": None,
              "current_bar_included": None, "current_bar_exclusion_verified": None,
              "requested_bars": None, "returned_bars": None,
              "series_first_date": None, "series_server_first_date": None,
              "series_bars_count": None, "synchronized_before": None,
              "synchronized_after": None, "metadata_file": str(metadata_path) if metadata_path else None,
              "symbol": None, "timeframe": None}
    result["errors"].extend(metadata_errors)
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
                    server_time = datetime.strptime(row["timestamp_server"], "%Y.%m.%d %H:%M:%S")
                    expected_epoch = calendar.timegm(server_time.timetuple())
                    if epoch != expected_epoch:
                        result["epoch_text_mismatches"] += 1
                        raise ValueError(f"timestamp_epoch does not match timestamp_server encoding ({epoch} != {expected_epoch})")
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
                    result["first_timestamp_server"] = result["first_timestamp_server"] or row["timestamp_server"]
                    result["last_timestamp_server"] = row["timestamp_server"]
                    previous = epoch
                except (ValueError, TypeError, OverflowError) as error:
                    result["malformed_records"] += 1
                    result["errors"].append(f"line {line_number}: {error}")
    except (OSError, UnicodeError, csv.Error) as error:
        result["errors"].append(f"unable to read CSV: {error}")
    result["timeframe_seconds"] = PERIOD_SECONDS.get(result["timeframe"])
    if metadata:
        meta_symbol = metadata.get(("instrument", "symbol"))
        if meta_symbol and result["symbol"] and meta_symbol != result["symbol"]:
            result["errors"].append("metadata symbol does not match CSV symbol")
        section_symbol = metadata.get((result["timeframe"] or "", "symbol"))
        if section_symbol and result["symbol"] and section_symbol != result["symbol"]:
            result["errors"].append("timeframe metadata symbol does not match CSV symbol")
        for count_key in ("exported_rows", "actual_bars_exported"):
            expected_rows = metadata.get((result["timeframe"] or "", count_key))
            if expected_rows is not None:
                try:
                    if int(expected_rows) != result["rows"]:
                        result["errors"].append(f"metadata {count_key} does not match CSV row count")
                except ValueError:
                    result["errors"].append(f"metadata {count_key} is not an integer")
        result["timezone_conversion"] = metadata.get(("export", "timestamp_conversion"))
        if result["timezone_conversion"] is None:
            basis = metadata.get(("export", "timestamp_basis"), "").lower()
            result["timezone_conversion"] = "none" if "no utc conversion applied" in basis else "not recorded"
        section = result["timeframe"] or ""
        result["retrieval_status"] = metadata.get((section, "completion_status"))
        result["boundary_scope"] = metadata.get((section, "boundary_scope"))
        if result["retrieval_status"] is not None:
            result["retrieval_complete"] = result["retrieval_status"] in {
                "COMPLETE_TO_AVAILABLE_BOUNDARY", "COMPLETE_TO_CONFIGURED_LIMIT"
            }
        result["current_bar_included"] = metadata.get(("export", "current_bar_included"))
        last_bar = metadata.get((section, "series_lastbar_date"))
        if result["current_bar_included"] == "false" and last_bar and result["last_timestamp_server"]:
            try:
                last_exported = datetime.strptime(result["last_timestamp_server"], "%Y.%m.%d %H:%M:%S")
                current_open = datetime.strptime(last_bar, "%Y.%m.%d %H:%M:%S")
                result["current_bar_exclusion_verified"] = last_exported < current_open
            except ValueError:
                result["errors"].append("invalid series_lastbar_date metadata")
        for output_key, metadata_key in (
            ("requested_bars", "requested_bars"),
            ("returned_bars", "returned_bars"),
            ("series_first_date", "series_first_date"),
            ("series_server_first_date", "series_server_first_date"),
            ("series_bars_count", "series_bars_count"),
            ("synchronized_before", "series_synchronized_before"),
            ("synchronized_after", "series_synchronized_after"),
        ):
            raw = metadata.get((section, metadata_key))
            if raw is None and output_key == "synchronized_after":
                raw = metadata.get((section, "series_synchronized"))
            if raw is not None:
                result[output_key] = raw
        if result["retrieval_status"] == "COMPLETE_TO_AVAILABLE_BOUNDARY":
            result["dataset_boundary_assessment"] = (
                "terminal-local series boundary observed; broker-wide completeness not established"
            )
        elif result["retrieval_status"] == "COMPLETE_TO_CONFIGURED_LIMIT":
            result["dataset_boundary_assessment"] = (
                "configured retrieval limit reached; earlier history not established"
            )
        elif result["returned_bars"] is not None:
            try:
                returned = int(result["returned_bars"])
                requested = int(result["requested_bars"] or 0)
                sync_after = result["synchronized_after"] == "true"
                if returned >= requested and requested > 0:
                    result["dataset_boundary_assessment"] = "request-count capped; earlier coverage not established"
                elif sync_after:
                    result["dataset_boundary_assessment"] = "synchronized short response; compare server and terminal first dates; completeness not established"
                else:
                    result["dataset_boundary_assessment"] = "synchronization unresolved; coverage assessment inconclusive"
            except ValueError:
                result["dataset_boundary_assessment"] = "invalid count metadata; completeness not established"
    conversion = str(result["timezone_conversion"]).strip().lower()
    if conversion not in ("none", "no", "false", "not applied") and conversion != "metadata unavailable":
        result["errors"].append("timestamp conversion is not 'none'; epoch/text consistency requires an explicit timezone mapping")
    result["structurally_valid"] = (not result["errors"] and result["rows"] > 0
                                     and result["duplicate_timestamps"] == 0
                                     and result["ordering_violations"] == 0)
    result["valid"] = result["structurally_valid"]
    return result


def validate_pages(page_paths: list[Path], batch_size: int | None = None) -> dict:
    """Validate page CSVs ordered newest page to oldest page, as stored by the MT5 exporter."""
    pages = []
    errors = []
    empty_pages = 0
    short_pages = 0
    duplicates = 0
    ordering_violations = 0
    boundary_gaps = 0
    no_progress = False
    for index, path in enumerate(page_paths, start=1):
        page = validate(path)
        pages.append(page)
        if page.get("rows", 0) == 0:
            empty_pages += 1
            errors.append(f"page {index} is empty")
        if not page.get("structurally_valid", page.get("valid", False)):
            errors.append(f"page {index} failed structural validation")
        if index > 1 and page.get("rows", 0) and pages[index - 2].get("rows", 0):
            previous = pages[index - 2]
            if (page.get("symbol"), page.get("timeframe")) != (previous.get("symbol"), previous.get("timeframe")):
                errors.append(f"page {index} symbol/timeframe does not match page {index-1}")
        count = page.get("rows", 0)
        if batch_size and count < batch_size:
            short_pages += 1
        duplicates += page.get("duplicate_timestamps", 0)
        ordering_violations += page.get("ordering_violations", 0)
        if index > 1 and count and pages[index - 2].get("rows", 0):
            newer, older = pages[index - 2], page
            newer_first = newer.get("first_timestamp_epoch")
            older_first = older.get("first_timestamp_epoch")
            older_last = older.get("last_timestamp_epoch")
            if None not in (newer_first, older_first, older_last):
                if older_first >= newer_first:
                    no_progress = True
                    errors.append(f"page {index} made no backward progress")
                if older_last >= newer_first:
                    duplicates += 1
                    errors.append(f"page {index} overlaps the preceding newer page")
                elif (newer.get("timeframe_seconds") and newer_first - older_last
                      > newer["timeframe_seconds"]):
                    boundary_gaps += 1
    return {"page_count": len(pages), "pages": pages, "errors": errors,
            "empty_pages": empty_pages, "short_pages": short_pages,
            "duplicate_timestamps": duplicates, "ordering_violations": ordering_violations,
            "candidate_boundary_gaps": boundary_gaps, "no_progress": no_progress,
            "structurally_valid": bool(pages) and not errors and duplicates == 0 and ordering_violations == 0,
            "historical_completeness_established": False}


def validate_resume_state(path: Path, expected_config: dict | None = None,
                          page_paths: list[Path] | None = None) -> dict:
    """Check the key/value checkpoint shape and optionally bind it to config and page files."""
    values, errors = {}, []
    try:
        with path.open("r", newline="", encoding="utf-8-sig") as stream:
            reader = csv.reader(stream)
            if next(reader, None) != ["key", "value"]:
                return {"valid": False, "errors": ["resume state header mismatch"], "values": {}}
            for line_number, row in enumerate(reader, start=2):
                if len(row) != 2:
                    errors.append(f"resume state line {line_number}: expected 2 columns")
                elif row[0] in values:
                    errors.append(f"resume state duplicate key: {row[0]}")
                else:
                    values[row[0]] = row[1]
    except (OSError, UnicodeError, csv.Error) as error:
        return {"valid": False, "errors": [f"unable to read resume state: {error}"], "values": {}}
    required = {"schema", "exporter_version", "symbol", "timeframe", "initial_requested", "batch_size", "max_pages",
                "max_total", "pagination", "include_current", "retry_count", "retry_delay_ms",
                "pages_completed", "actual_bars_exported", "next_cursor"}
    missing = sorted(required - values.keys())
    if missing:
        errors.append("resume state missing keys: " + ", ".join(missing))
    for key, value in (expected_config or {}).items():
        expected_value = str(value).lower() if isinstance(value, bool) else str(value)
        if values.get(key) != expected_value:
            errors.append(f"resume state incompatible for {key}")
    pages = int(values.get("pages_completed", "0")) if values.get("pages_completed", "0").isdigit() else 0
    if values.get("max_pages", "0").isdigit() and pages > int(values["max_pages"]):
        errors.append("resume page count exceeds max_pages")
    if values.get("actual_bars_exported", "0").isdigit() and values.get("max_total", "0").isdigit():
        if int(values["actual_bars_exported"]) > int(values["max_total"]):
            errors.append("resume row count exceeds max_total")
    if page_paths is not None:
        if len(page_paths) != pages:
            errors.append("resume page count does not match checkpoint")
        elif any(not page.is_file() for page in page_paths):
            errors.append("resume page file is missing")
        else:
            page_report = validate_pages(page_paths)
            if not page_report["structurally_valid"]:
                errors.append("resume pages failed page-set validation")
            expected_rows = int(values.get("actual_bars_exported", "0")) if values.get("actual_bars_exported", "0").isdigit() else -1
            if sum(page.get("rows", 0) for page in page_report["pages"]) != expected_rows:
                errors.append("resume page rows do not match checkpoint")
            if page_paths and page_report["pages"][-1].get("first_timestamp_epoch") is not None:
                expected_cursor = page_report["pages"][-1]["first_timestamp_epoch"] - 1
                if values.get("next_cursor") != str(expected_cursor):
                    errors.append("resume cursor does not match the oldest checkpoint page")
    return {"valid": not errors, "errors": errors, "values": values,
            "pages_completed": pages, "resumable": not errors and pages > 0}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv_file", type=Path, nargs="?", help="one timeframe CSV from the MT5 exporter")
    parser.add_argument("--metadata", type=Path, help="metadata CSV (auto-detected when omitted)")
    parser.add_argument("--pages", nargs="+", type=Path, help="page CSVs ordered newest page to oldest page")
    parser.add_argument("--batch-size", type=int, help="expected full page size for short-page reporting")
    args = parser.parse_args()
    if not args.pages and args.csv_file is None:
        parser.error("provide csv_file or --pages")
    result = validate_pages(args.pages, args.batch_size) if args.pages else validate(args.csv_file, args.metadata)
    print(json.dumps(result, indent=2))
    return 0 if result.get("structurally_valid", result.get("valid")) else 1


if __name__ == "__main__":
    sys.exit(main())
