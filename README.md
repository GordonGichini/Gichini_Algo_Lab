# PULSE75 / Deriv Quant

PULSE75 is a quantitative research project for Deriv synthetic markets, initially targeting Volatility 75 Index. The EA remains signal-only: M2–M6 modules describe closed-candle price and risk context; they do not generate trade signals or submit/modify broker orders.

## Current status

- M1's source audit found initialization and candle logging only, with no order APIs. The M2 integration now changes the EA source; the previous EA hash match to the retained installation no longer describes the current repository source.
- The standalone history exporter has bounded backward pagination and checkpoint/resume. The latest six-timeframe paginated export and controlled H4 interruption/resume test completed on 2026-12-23; all six exports passed structural validation.
- M5 source-complete release is the parent baseline at `e03d77a`; user-provided evidence records standalone 35/0, production EA compilation, and H4/M15 runtime logs. The current M6 branch is based on that source-complete M5 commit.
- W1/D1/H4 reached the available terminal boundary. H1/M15/M1 reached the 20,000-bar configured limit; coverage expansion for those timeframes remains outstanding. No broker-wide completeness claim is made.
- The M1 tick-gap investigation is recorded in [its report](docs/research/M0_M1_TICK_GAP_DIAGNOSTIC_2026-12-19.md); its observed gaps remain qualified as missing from the returned MT5 tick history.
- Runtime export, resume, and coverage results are in [the M0 report](docs/research/M0_V75_EXPORT_2026-12-19.md).
- M2 is complete: `MQL5/Include/PULSE75/MarketData.mqh` provides bounded independent W1/D1/H4/H1/M15 closed-bar caches and the EA polls them on tick and timer events. The user reports the deterministic MT5 self-test passed 27 checks with zero failures and the EA detected candle events on M5. See the [M2 research record](docs/research/M2_MULTITIMEFRAME_MARKET_DATA_2026-12-23.md).
- M3 hypothetical risk engine is runtime-accepted from the user-reported 2026-12-24 MT5 self-test: 43 checks, 0 failures, no orders submitted. On USD 0.12 equity, 1% is USD 0.0012; the engine correctly rejects the 0.01 minimum volume because its estimated stop loss is about USD 0.06 (50% of equity). The module uses an equity-based budget, `OrderCalcProfit()` and safe volume normalization. See the [M3 research and implementation record](docs/research/M3_HYPOTHETICAL_RISK_ENGINE.md).
- M4 market structure is the accepted base milestone for this M5 branch at `6fefe87`. The base commit's retained docs record the earlier 79-check/10-failure run and do not contain a corrected MT5 runtime transcript; M5 does not claim that transcript as verified evidence. See the [M4 research and rules](docs/research/M4_MARKET_STRUCTURE_ENGINE.md).
- M5 is a descriptive, closed-bar H4 price-pattern classifier. It does not submit signals or orders and cannot infer participant intent, actual liquidity, or predictive value. Acceptance requires MetaEditor compilation, the MQL self-test, and active MT5 integration evidence. See the [M5 specification and research record](docs/research/M5_AMD_STATE_MACHINE.md).
- M6 implementation is in progress on `feat/m6-liquidity-fvg-ce`: independent W1/D1/H4/H1/M15 liquidity/FVG series consume M2 closed candles and M4 confirmed swings. Python suite passes 69 tests. The corrected MQL self-test passed 52/52 on V75 H4 in active MT5 on 2026-12-24 at 13:16:25. Production M6 initialization is demonstrated on V75 M15; five-timeframe closed-candle processing is not fully confirmed. See the [M6 specification and research record](docs/research/M6_LIQUIDITY_FVG_CE.md).

See [Project status](docs/PROJECT_STATUS.md), [Roadmap](docs/ROADMAP.md), [Architecture](docs/ARCHITECTURE.md), [Decisions](docs/DECISIONS.md), [Testing](docs/TESTING.md), and [Next session](docs/NEXT_SESSION.md).

## Repository layout

```text
MQL5/Experts/Pulse75.mq5                Signal-only EA
MQL5/Include/PULSE75/MarketData.mqh     Reusable multi-timeframe closed-bar engine
MQL5/Include/PULSE75/RiskTypes.mqh      Hypothetical risk request/result and reason types
MQL5/Include/PULSE75/RiskCalculator.mqh Pure risk validation and volume sizing
MQL5/Include/PULSE75/InstrumentRiskContext.mqh Live MT5 property/P&L adapter
MQL5/Include/PULSE75/StructureTypes.mqh   Market-structure records and classifications
MQL5/Include/PULSE75/SwingDetector.mqh    Confirmed 2x2 pivot detector
MQL5/Include/PULSE75/MarketStructure.mqh  Multi-timeframe structure state machine
MQL5/Include/PULSE75/AMDTypes.mqh         AMD state and evidence records
MQL5/Include/PULSE75/AMDRangeDetector.mqh Confirmed-swing range and ATR calculations
MQL5/Include/PULSE75/AMDStateMachine.mqh  Closed-bar AMD transitions
MQL5/Include/PULSE75/AMDEngine.mqh        H4 M2/M4 integration facade
MQL5/Include/PULSE75/M6Types.mqh         M6 records, states, config and identifiers
MQL5/Include/PULSE75/LiquidityEngine.mqh Confirmed swing pools and sweep lifecycle
MQL5/Include/PULSE75/FVGEngine.mqh       Three-candle FVG and CE lifecycle
MQL5/Include/PULSE75/LiquidityFVGEngine.mqh Independent multi-timeframe M6 coordinator
MQL5/Scripts/PULSE75_TestMarketData.mq5 Deterministic market-data helper tests
MQL5/Scripts/PULSE75_TestRisk.mq5       Pure and live MT5 risk self-test; no orders
MQL5/Scripts/PULSE75_TestMarketStructure.mq5 Deterministic M4 and M2 integration checks
MQL5/Scripts/PULSE75_TestAMD.mq5         Deterministic M5 fixtures and integration check
MQL5/Scripts/PULSE75_TestLiquidityFVG.mq5 Deterministic M6 fixtures; no orders
MQL5/Scripts/PULSE75_ExportHistory.mq5  Separate MT5 history exporter
MQL5/Scripts/PULSE75_DiagnoseM1Gaps.mq5 Independent M1 tick-gap diagnostic
tools/validate_export.py                Offline CSV/page/checkpoint validator
tests/test_validate_export.py            Validator regression fixtures
tests/test_liquidity_fvg_reference.py     Independent M6 behavior oracle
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
