# PULSE75 / Deriv Quant

PULSE75 is a quantitative research project for Deriv synthetic markets, initially targeting Volatility 75 Index. The EA remains signal-only: it logs chart/symbol information and new candles, does not implement strategy signals, and does not submit or modify broker orders.

## Current status

- M1's source audit found initialization and candle logging only, with no order APIs. The M2 integration now changes the EA source; the previous EA hash match to the retained installation no longer describes the current repository source.
- The standalone history exporter has bounded backward pagination and checkpoint/resume. The latest six-timeframe paginated export and controlled H4 interruption/resume test completed on 2026-12-23; all six exports passed structural validation.
- The offline validator has 16 passing tests, including page overlap, no-progress, resume state, and current-bar checks.
- W1/D1/H4 reached the available terminal boundary. H1/M15/M1 reached the 20,000-bar configured limit; coverage expansion for those timeframes remains outstanding. No broker-wide completeness claim is made.
- The M1 tick-gap investigation is recorded in [its report](docs/research/M0_M1_TICK_GAP_DIAGNOSTIC_2026-12-19.md); its observed gaps remain qualified as missing from the returned MT5 tick history.
- Runtime export, resume, and coverage results are in [the M0 report](docs/research/M0_V75_EXPORT_2026-12-19.md).
- M2 is in progress: `MQL5/Include/PULSE75/MarketData.mqh` provides bounded independent W1/D1/H4/H1/M15 closed-bar caches and the EA polls them on tick and timer events. A deterministic MQL5 self-test is available; compile passed, while self-test execution and full five-timeframe runtime evidence remain pending. See the [M2 research record](docs/research/M2_MULTITIMEFRAME_MARKET_DATA_2026-12-23.md).

See [Project status](docs/PROJECT_STATUS.md), [Roadmap](docs/ROADMAP.md), [Architecture](docs/ARCHITECTURE.md), [Decisions](docs/DECISIONS.md), [Testing](docs/TESTING.md), and [Next session](docs/NEXT_SESSION.md).

## Repository layout

```text
MQL5/Experts/Pulse75.mq5                Signal-only EA
MQL5/Include/PULSE75/MarketData.mqh     Reusable multi-timeframe closed-bar engine
MQL5/Scripts/PULSE75_TestMarketData.mq5 Deterministic market-data helper tests
MQL5/Scripts/PULSE75_ExportHistory.mq5  Separate MT5 history exporter
MQL5/Scripts/PULSE75_DiagnoseM1Gaps.mq5 Independent M1 tick-gap diagnostic
tools/validate_export.py                Offline CSV/page/checkpoint validator
tests/test_validate_export.py            Validator regression fixtures
docs/                                     Project records and research
```

Compiled `.ex5` files, logs, credentials, and raw/processed datasets are excluded from Git.

## Export and validate

Compile `MQL5/Scripts/PULSE75_ExportHistory.mq5` in MetaEditor for the intended active terminal. Verify **File → Open Data Folder** before copying the `.mq5` and `.ex5` into that terminal's `MQL5/Scripts/PULSE75/`. Refresh Navigator, attach a `Volatility 75 Index` chart, and run the exporter.

Pagination defaults are bounded: first page 5,000 bars, subsequent pages 1,000 bars, at most 20 pages and 20,000 total bars per timeframe, 3 attempts per page with 1,000 ms delay. The forming bar is excluded. Existing checkpoints resume only when all saved configuration values match. A boundary status means the MT5 terminal series boundary was reached; it does not prove the broker's full server history is complete.

Final CSVs are written under the active Data Folder's `MQL5/Files/PULSE75/exports/`. Incomplete runs use `.partial.csv` and keep their resume files. Validate one finished dataset with:

```bash
python3 tools/validate_export.py path/to/Volatility_75_Index_PERIOD_M15.csv
```

Validate persisted page files ordered newest to oldest with:

```bash
python3 tools/validate_export.py --pages path/to/page_1.csv path/to/page_2.csv --batch-size 1000
```

Run tests with `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v`.

## Development principles

- Keep the EA signal-only; automated execution is not part of v0.1.
- Use closed bars for confirmed analysis and avoid look-ahead bias.
- Preserve raw sources and metadata; do not commit large market datasets.
- Separate structural integrity from historical coverage.
- Progress sequentially through documented milestones; do not infer strategy performance.
