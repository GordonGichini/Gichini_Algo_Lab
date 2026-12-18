# PULSE75 / Deriv Quant

PULSE75 is a quantitative research project for Deriv synthetic markets. Volatility 75 Index (V75) is the initial instrument. The current MetaTrader 5 Expert Advisor is a signal-only foundation: it logs chart and symbol information and reports new candles. It does not generate strategy signals or submit broker orders.

## Current status

- The user reports the M1 smoke test passed: fresh compile, V75 M15 attachment, initialization, symbol-property retrieval, and new-candle logging.
- M0 exporter v0.1 is implemented and compiled by MetaEditor with 0 errors and 0 warnings; real terminal export is pending.
- The exact MT5 chart symbol is `Volatility 75 Index`; historical coverage remains unknown.

See [Project status](docs/PROJECT_STATUS.md), [Roadmap](docs/ROADMAP.md), [Architecture](docs/ARCHITECTURE.md), [Decisions](docs/DECISIONS.md), [Testing](docs/TESTING.md), and [Next session](docs/NEXT_SESSION.md).

## Repository layout

```text
MQL5/Experts/Pulse75.mq5                Signal-only EA foundation
MQL5/Scripts/PULSE75_ExportHistory.mq5  Standalone OHLC history exporter
tools/validate_export.py                Offline CSV validator
tests/test_validate_export.py            Validator fixture tests
docs/                                     Project status and engineering notes
```

Generated `.ex5` files, logs, secrets, virtual environments, and raw or processed market datasets are excluded by `.gitignore`. Do not commit credentials or large market data.

## Compile and run the exporter

Open `MQL5/Scripts/PULSE75_ExportHistory.mq5` in the active MetaEditor and compile it. Copy the source and compiled `.ex5` into the active terminal's `MQL5/Scripts` directory, refresh Navigator, then run it from a `Volatility 75 Index` chart. Instructions are in [Testing](docs/TESTING.md).

Files are written inside the terminal sandbox at `MQL5/Files/PULSE75/exports/`, one CSV per timeframe plus a metadata CSV. Use **File → Open Data Folder** in MT5 to retrieve them. Validate a CSV with `python3 tools/validate_export.py path/to/export.csv`.

## Development principles

- Keep the EA signal-only; live order execution requires separate explicit authorization.
- Use closed bars for confirmed analysis and avoid look-ahead bias.
- Preserve raw data separately from derived data, with reproducible metadata.
- Validate coverage and quality before using a dataset for research.
- Progress sequentially through documented milestones; do not infer strategy performance.
