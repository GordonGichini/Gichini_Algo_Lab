# Testing and validation

## Evidence recorded

- Repository EA source SHA-256 matches the source in the active MT5 Experts directory: `af3798eb0b1c6e85e28c374cda0f0ec777be9b266e6a9b810c167bb4efb21860`.
- Existing active-terminal logs record `Pulse75` loaded on `Volatility 75 Index,D1`, successful initialization, and the symbol properties listed in `PROJECT_STATUS.md`.
- Source inspection found no trading/order submission calls.
- This repository source has not yet been independently compiled during this baseline. A pre-existing `.ex5` is not compile evidence.
- No new-candle log has been verified. No automated test suite exists yet.

## M1 manual validation checklist

1. Open the repository source `MQL5/Experts/Pulse75.mq5` in MetaEditor. Compile it with the active MT5 MetaEditor. Confirm the compile output reports **0 errors**; note warnings and preserve the output or log. Check that the resulting `.ex5` timestamp corresponds to this compile.
2. In MT5, use **File → Open Data Folder** to locate the active terminal's `MQL5/Experts` directory. Copy the freshly compiled `Pulse75.mq5` and matching `.ex5` there. Do not deploy a stale binary. Refresh Navigator (or restart MT5 if needed).
3. Open the exact `Volatility 75 Index` M15 chart. Attach PULSE75 from Navigator. Keep algorithmic trading disabled if desired; this EA has no order-submission code. Confirm Inputs and chart context are for the intended chart.
4. Open **Toolbox → Experts**. Confirm `PULSE75 v0.1 INITIALIZING`, `Operating mode: SIGNAL ONLY`, the symbol and `PERIOD_M15`, `SYMBOL SPECIFICATIONS`, and `PULSE75 INITIALIZED SUCCESSFULLY`. Record the time and preserve the log evidence.
5. Leave the chart connected until the next M15 bar begins. Confirm a `New candle detected:` entry appears in Experts after that boundary. Do not claim this check passed until the line is observed.
6. Record the terminal build, source hash, compile result, chart symbol/timeframe, initialization lines, candle line, and any errors. Confirm no positions or orders were submitted.

## M0 exporter acceptance checks (planned)

- Unit checks for CSV schema, timestamp parsing, OHLC invariants, numeric bounds, duplicate detection, strict ordering, and deterministic formatting.
- Integration check against MT5 `CopyRates` for each requested timeframe and exact symbol, including empty/partial-history behavior and copy errors.
- Coverage report includes requested/actual first and last timestamps, count, candidate gaps under a documented calendar, duplicate/malformed counts, and source metadata.
- Fixture tests include missing candles, duplicates, malformed rows, out-of-order rows, and a valid export. No synthetic candles are added.
- Repeat export comparison checks reproducibility and records history revisions rather than silently overwriting evidence.

No M0 exporter or tests have been implemented or run yet.
