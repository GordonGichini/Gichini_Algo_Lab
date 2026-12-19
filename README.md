# PULSE75 / Deriv Quant

PULSE75 is a quantitative research project for Deriv synthetic markets, initially targeting Volatility 75 Index. The EA remains signal-only: it logs chart/symbol information and new candles, does not implement strategy signals, and does not submit or modify broker orders.

## Current status

- M1 remains passed according to the user's reported MT5 evidence; the EA source is unchanged and its SHA-256 still matches the retained installation.
- The standalone history exporter now has bounded backward pagination, page checkpoints, resume validation, and configured limits. Its latest source compiles in MetaEditor with 0 errors and 0 warnings.
- The offline validator has 16 passing tests, including page overlap, no-progress, resume state, and current-bar checks.
- The latest real export is from the earlier single-page exporter. It is structurally valid, but the new pagination implementation has not yet been deployed or run in MT5.
- MT5 historical coverage is not established. The actual run and coverage figures are in [the M0 report](docs/research/M0_V75_EXPORT_2026-12-19.md).

See [Project status](docs/PROJECT_STATUS.md), [Roadmap](docs/ROADMAP.md), [Architecture](docs/ARCHITECTURE.md), [Decisions](docs/DECISIONS.md), [Testing](docs/TESTING.md), and [Next session](docs/NEXT_SESSION.md).

## Repository layout

```text
MQL5/Experts/Pulse75.mq5                Signal-only EA
MQL5/Scripts/PULSE75_ExportHistory.mq5  Separate MT5 history exporter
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
