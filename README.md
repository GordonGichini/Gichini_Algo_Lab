# PULSE75 / Deriv Quant

PULSE75 is a quantitative research project for Deriv synthetic markets. Volatility 75 Index (V75) is the initial instrument. The current MetaTrader 5 Expert Advisor is a signal-only foundation: it logs chart and symbol information and reports new candles. It does not generate strategy signals or submit broker orders.

## Current status

- The EA source is in `MQL5/Experts/Pulse75.mq5` and matches the source in the active MT5 installation by SHA-256.
- Existing MT5 logs record attachment to Volatility 75 Index on D1 and successful initialization, including symbol specifications.
- New-candle logging and a fresh compile from this repository source still need independent verification.
- M0 historical coverage review and OHLC export are not implemented.

See [Project status](docs/PROJECT_STATUS.md), [Roadmap](docs/ROADMAP.md), [Architecture](docs/ARCHITECTURE.md), [Decisions](docs/DECISIONS.md), [Testing](docs/TESTING.md), and [Next session](docs/NEXT_SESSION.md).

## Repository layout

```text
MQL5/Experts/Pulse75.mq5    Signal-only EA foundation
docs/                       Project status, design, and validation notes
```

Generated `.ex5` files, logs, secrets, virtual environments, and raw or processed market datasets are excluded by `.gitignore`. Do not commit credentials or large market data.

## Compile and install

Open `MQL5/Experts/Pulse75.mq5` in MetaEditor and compile it. Confirm the Toolbox reports 0 errors (record warnings as well). Follow the detailed M1 checklist in [Testing](docs/TESTING.md) to deploy that compiled source to the active MT5 Experts directory, attach it to a V75 M15 chart, and verify initialization and the next candle log. Do not treat the pre-existing `.ex5` file as proof that this repository source was freshly compiled.

## Development principles

- Keep the EA signal-only; live order execution requires separate explicit authorization.
- Use closed bars for confirmed analysis and avoid look-ahead bias.
- Preserve raw data separately from derived data, with reproducible metadata.
- Validate coverage and quality before using a dataset for research.
- Progress sequentially through documented milestones; do not infer strategy performance.
