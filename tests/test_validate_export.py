import csv
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path

from tools.validate_export import FIELDS, validate, validate_pages, validate_resume_state


class ValidateExportTests(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.path = Path(self.tempdir.name) / "fixture.csv"

    def tearDown(self):
        self.tempdir.cleanup()

    def write_rows(self, rows, fields=FIELDS, path=None):
        path = path or self.path
        with path.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, fieldnames=fields)
            writer.writeheader()
            writer.writerows(rows)
        return path

    @staticmethod
    def row(epoch="1766000000", **updates):
        stamp = datetime.fromtimestamp(int(epoch), timezone.utc).strftime("%Y.%m.%d %H:%M:%S")
        row = {"symbol": "Volatility 75 Index", "timeframe": "PERIOD_M15",
               "timestamp_epoch": epoch, "timestamp_server": stamp,
               "open": "100.00", "high": "101.00", "low": "99.00", "close": "100.50",
               "tick_volume": "12", "spread": "0", "real_volume": "0"}
        row.update(updates)
        return row

    def test_valid_rows_and_candidate_gap(self):
        self.write_rows([self.row(), self.row("1766001800")])
        result = validate(self.path)
        self.assertTrue(result["valid"])
        self.assertEqual(result["rows"], 2)
        self.assertEqual(result["candidate_gaps"], 1)

    def test_duplicate_and_out_of_order_are_reported(self):
        self.write_rows([self.row("1766000100"), self.row("1766000100"), self.row("1766000000")])
        result = validate(self.path)
        self.assertEqual(result["duplicate_timestamps"], 1)
        self.assertEqual(result["ordering_violations"], 2)
        self.assertFalse(result["valid"])

    def test_invalid_ohlc_and_malformed_numeric_are_rejected(self):
        self.write_rows([self.row("1766000000", high="98.00"), self.row("1766000900", open="nan")])
        result = validate(self.path)
        self.assertFalse(result["valid"])
        self.assertEqual(result["malformed_records"], 2)


    def test_timestamp_epoch_text_mismatch_is_rejected(self):
        self.write_rows([self.row(timestamp_server="2025.12.18 00:53:20")])
        result = validate(self.path)
        self.assertFalse(result["valid"])
        self.assertEqual(result["epoch_text_mismatches"], 1)

    def test_metadata_timezone_and_boundary_assessment(self):
        self.write_rows([self.row()])
        metadata = Path(self.tempdir.name) / "metadata.csv"
        with metadata.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.writer(stream)
            writer.writerow(["section", "key", "value"])
            writer.writerow(["export", "timestamp_basis", "MT5 broker-server time; epoch is Unix seconds; no UTC conversion applied"])
            writer.writerow(["PERIOD_M15", "requested_bars", "5000"])
            writer.writerow(["PERIOD_M15", "returned_bars", "1"])
            writer.writerow(["PERIOD_M15", "series_synchronized", "true"])
        result = validate(self.path, metadata)
        self.assertTrue(result["valid"])
        self.assertEqual(result["timezone_conversion"], "none")
        self.assertEqual(result["synchronized_after"], "true")
        self.assertIn("synchronized short response", result["dataset_boundary_assessment"])


    def test_paginated_pages_are_checked_newest_to_oldest(self):
        newer = self.write_rows([self.row("1766001800"), self.row("1766002700")], path=Path(self.tempdir.name)/"page_1.csv")
        older = self.write_rows([self.row("1766000000"), self.row("1766000900")], path=Path(self.tempdir.name)/"page_2.csv")
        result = validate_pages([newer, older], batch_size=2)
        self.assertTrue(result["structurally_valid"])
        self.assertEqual(result["page_count"], 2)
        self.assertFalse(result["historical_completeness_established"])

    def test_overlap_at_page_boundary_is_rejected(self):
        newer = self.write_rows([self.row("1766001800"), self.row("1766002700")], path=Path(self.tempdir.name)/"page_1.csv")
        older = self.write_rows([self.row("1766000900"), self.row("1766001800")], path=Path(self.tempdir.name)/"page_2.csv")
        result = validate_pages([newer, older])
        self.assertFalse(result["structurally_valid"])
        self.assertEqual(result["duplicate_timestamps"], 1)
        self.assertIn("overlaps", " ".join(result["errors"]))

    def test_candidate_gap_between_pages_is_not_called_missing_history(self):
        newer = self.write_rows([self.row("1766002700"), self.row("1766003600")], path=Path(self.tempdir.name)/"page_1.csv")
        older = self.write_rows([self.row("1766000000"), self.row("1766000900")], path=Path(self.tempdir.name)/"page_2.csv")
        result = validate_pages([newer, older])
        self.assertTrue(result["structurally_valid"])
        self.assertEqual(result["candidate_boundary_gaps"], 1)
        self.assertFalse(result["historical_completeness_established"])

    def test_no_progress_and_unsorted_page_are_reported(self):
        newer = self.write_rows([self.row("1766001800"), self.row("1766002700")], path=Path(self.tempdir.name)/"page_1.csv")
        older = self.write_rows([self.row("1766002700"), self.row("1766003600")], path=Path(self.tempdir.name)/"page_2.csv")
        result = validate_pages([newer, older])
        self.assertTrue(result["no_progress"])
        self.assertFalse(result["structurally_valid"])

    def test_short_and_empty_pages_are_reported(self):
        full = self.write_rows([self.row("1766001800"), self.row("1766002700")], path=Path(self.tempdir.name)/"page_1.csv")
        empty = self.write_rows([], path=Path(self.tempdir.name)/"page_2.csv")
        result = validate_pages([full, empty], batch_size=2)
        self.assertEqual(result["empty_pages"], 1)
        self.assertEqual(result["short_pages"], 1)
        self.assertFalse(result["structurally_valid"])

    def test_page_set_rejects_symbol_or_timeframe_changes(self):
        newer = self.write_rows([self.row("1766001800"), self.row("1766002700")], path=Path(self.tempdir.name)/"page_1.csv")
        older = self.write_rows([self.row("1766000000", symbol="Different Index"), self.row("1766000900", symbol="Different Index")], path=Path(self.tempdir.name)/"page_2.csv")
        result = validate_pages([newer, older])
        self.assertFalse(result["structurally_valid"])
        self.assertIn("symbol/timeframe", " ".join(result["errors"]))

    def test_unsorted_rows_inside_a_page_are_invalid(self):
        page = self.write_rows([self.row("1766001800"), self.row("1766000900")], path=Path(self.tempdir.name)/"page_1.csv")
        result = validate_pages([page])
        self.assertGreater(result["ordering_violations"], 0)
        self.assertFalse(result["structurally_valid"])

    def test_resume_checkpoint_matches_config_and_interrupted_pages(self):
        state = Path(self.tempdir.name)/"resume_state.csv"
        with state.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.writer(stream)
            writer.writerow(["key", "value"])
            for key, value in {"schema":"1", "symbol":"Volatility 75 Index", "timeframe":"PERIOD_M15",
                               "initial_requested":"5000", "batch_size":"1000", "max_pages":"20",
                               "max_total":"20000", "pagination":"true", "include_current":"false",
                               "exporter_version":"1.100", "retry_count":"3", "retry_delay_ms":"1000",
                               "pages_completed":"2", "actual_bars_exported":"4", "next_cursor":"1765999999"}.items():
                writer.writerow([key, value])
        page1 = self.write_rows([self.row("1766001800"), self.row("1766002700")], path=Path(self.tempdir.name)/"page_1.csv")
        page2 = self.write_rows([self.row("1766000000"), self.row("1766000900")], path=Path(self.tempdir.name)/"page_2.csv")
        pages = [page1, page2]
        config = {"symbol":"Volatility 75 Index", "timeframe":"PERIOD_M15", "batch_size":1000, "pagination":True}
        result = validate_resume_state(state, config, pages)
        self.assertTrue(result["valid"])
        self.assertTrue(result["resumable"])
        incompatible = validate_resume_state(state, {**config, "batch_size":500}, pages)
        self.assertFalse(incompatible["valid"])
        interrupted = validate_resume_state(state, config, pages[:1])
        self.assertFalse(interrupted["valid"])
        missing_pages = [page1, Path(self.tempdir.name)/"missing_page.csv"]
        missing = validate_resume_state(state, config, missing_pages)
        self.assertFalse(missing["valid"])
        self.assertTrue(any("missing" in error for error in missing["errors"]))

    def test_current_bar_exclusion_and_boundary_scope_are_separate(self):
        self.write_rows([self.row("1766000000")])
        metadata = Path(self.tempdir.name)/"meta.csv"
        with metadata.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.writer(stream)
            writer.writerow(["section", "key", "value"])
            writer.writerow(["export", "timestamp_basis", "MT5 broker-server time; epoch is Unix seconds; no UTC conversion applied"])
            writer.writerow(["export", "current_bar_included", "false"])
            writer.writerow(["PERIOD_M15", "series_lastbar_date", datetime.fromtimestamp(1766000900, timezone.utc).strftime("%Y.%m.%d %H:%M:%S")])
            writer.writerow(["PERIOD_M15", "completion_status", "COMPLETE_TO_CONFIGURED_LIMIT"])
            writer.writerow(["PERIOD_M15", "requested_bars", "1"])
            writer.writerow(["PERIOD_M15", "returned_bars", "1"])
        result = validate(self.path, metadata)
        self.assertTrue(result["current_bar_exclusion_verified"])
        self.assertEqual(result["retrieval_status"], "COMPLETE_TO_CONFIGURED_LIMIT")
        self.assertTrue(result["retrieval_complete"])
        self.assertIn("not established", result["dataset_boundary_assessment"])

    def test_terminal_boundary_does_not_claim_broker_history_complete(self):
        self.write_rows([self.row()])
        metadata = Path(self.tempdir.name)/"boundary_metadata.csv"
        with metadata.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.writer(stream)
            writer.writerow(["section", "key", "value"])
            writer.writerow(["export", "timestamp_basis", "MT5 broker-server time; epoch is Unix seconds; no UTC conversion applied"])
            writer.writerow(["PERIOD_M15", "completion_status", "COMPLETE_TO_AVAILABLE_BOUNDARY"])
            writer.writerow(["PERIOD_M15", "boundary_scope", "terminal_series"])
            writer.writerow(["PERIOD_M15", "requested_bars", "5000"])
            writer.writerow(["PERIOD_M15", "returned_bars", "1"])
            writer.writerow(["PERIOD_M15", "series_synchronized_after", "true"])
        result = validate(self.path, metadata)
        self.assertTrue(result["valid"])
        self.assertFalse(result["historical_coverage_established"])
        self.assertIn("terminal-local", result["dataset_boundary_assessment"])
        self.assertIn("broker-wide completeness not established", result["dataset_boundary_assessment"])

    def test_header_mismatch_is_rejected(self):
        self.write_rows([], fields=["symbol", "timestamp_epoch"])
        result = validate(self.path)
        self.assertFalse(result["valid"])
        self.assertIn("header mismatch", result["errors"][0])


if __name__ == "__main__":
    unittest.main()
