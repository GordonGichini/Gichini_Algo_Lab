# Testing and validation

## Evidence recorded

- User reports that M1 passed: fresh source compile, deployment, V75 M15 attachment, initialization, symbol-specification retrieval, and observed new-candle log. Runtime artifacts were not attached in this task.
- EA source remains unchanged and signal-only.
- MetaEditor compilation of `PULSE75_ExportHistory.mq5`: 0 errors, 0 warnings, 1.515 seconds (active MetaEditor; 2026-12-18). The generated `.ex5` is ignored by Git.
- Python validator fixture tests: 4 passed. Python syntax compilation passed using a `/tmp` bytecode cache.
- Public Deriv WebSocket smoke checks: active symbol matched `R_75`; two count=10 history pages returned 10 each with no overlap for the tested cursor; live tick subscription returned R_75 and was forgotten.
- These checks do not replace an actual MT5 export, full-history coverage review, or production tick pagination tests.

## Compile and run the M0 exporter

1. Open `MQL5/Scripts/PULSE75_ExportHistory.mq5` in MetaEditor associated with the active terminal. Compile; confirm 0 errors, record warnings, and save the compiler output.
2. Use MT5 **File → Open Data Folder → MQL5 → Scripts**. Copy the exporter `.mq5` and its compiled `.ex5` there, then refresh Navigator.
3. Open a `Volatility 75 Index` chart. Run the script from Navigator → Scripts. Leave `InpSymbol` blank to use the chart symbol, or set an exact terminal symbol. Start with a manageable `InpRequestedBars` (default 5000); leave `InpIncludeCurrentBar=false`.
4. Review **Toolbox → Experts** for each timeframe's status, requested/returned/exported counts, warnings, and the final completion message.
5. Files appear under **File → Open Data Folder → MQL5 → Files → PULSE75 → exports**. Expected: `<symbol>_<PERIOD>.csv` for W1, D1, H4, H1, M15, M1, and `<symbol>_metadata.csv`. Copy the files for analysis; the script does not write into this repository.
6. Validate each candle file from the repository root using `python3 tools/validate_export.py path/to/file.csv`. Save JSON output and the metadata with the dataset outside Git.

## Automated validator fixture tests

Run `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v`. Result on 2026-12-18: **4 tests passed**. Fixtures cover valid rows/candidate gaps, duplicates/out-of-order timestamps, invalid OHLC/non-numeric values, and a header mismatch. Run `PYTHONPYCACHEPREFIX=/tmp/pulse75-pycache python3 -m py_compile tools/validate_export.py` to check syntax without adding bytecode to the repository.

## Remaining integration checks

- Run the compiled script in active MT5 and record exact Experts output.
- Exercise successful, partial, empty, delayed synchronization, and file-error cases in MT5.
- Inspect the real CSV header, precision, current-bar exclusion, metadata, and all quality counters.
- Run the validator on actual exports and preserve coverage evidence. No completeness claim until history coverage is established.
- Repeat an export to assess row reproducibility while accounting for possible broker history revisions.
