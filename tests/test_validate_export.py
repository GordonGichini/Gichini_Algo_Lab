import csv
import tempfile
import unittest
from pathlib import Path

from tools.validate_export import FIELDS, validate


class ValidateExportTests(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.path = Path(self.tempdir.name) / "fixture.csv"

    def tearDown(self):
        self.tempdir.cleanup()

    def write_rows(self, rows, fields=FIELDS):
        with self.path.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, fieldnames=fields)
            writer.writeheader()
            writer.writerows(rows)

    @staticmethod
    def row(epoch="1766000000", **updates):
        row = {"symbol": "Volatility 75 Index", "timeframe": "PERIOD_M15",
               "timestamp_epoch": epoch, "timestamp_server": "2025.12.18 00:53:20",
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

    def test_header_mismatch_is_rejected(self):
        self.write_rows([], fields=["symbol", "timestamp_epoch"])
        result = validate(self.path)
        self.assertFalse(result["valid"])
        self.assertIn("header mismatch", result["errors"][0])


if __name__ == "__main__":
    unittest.main()
