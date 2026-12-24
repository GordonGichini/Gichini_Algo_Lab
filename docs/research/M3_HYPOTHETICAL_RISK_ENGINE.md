# M3 hypothetical risk engine

Research and specification record — 2026-12-23 (Africa/Nairobi project context).

## Objective and non-goals

Provide a reusable calculator for estimated account-currency loss and reward for a hypothetical Volatility 75 Index setup. It sizes under the locked 1% per-setup policy, validates permitted volume, and exposes the locked three-active-setup capacity check. It does not create signals, own setup lifecycles, reserve margin, or submit/modify broker orders.

## Source register

Accessed 2026-12-23. MetaQuotes references define platform behavior. Deriv materials describe product framing and where current contract terms are exposed; they do not replace the terminal's live symbol specification. Quantitative works inform interpretation, not the locked 1% choice.

| Source | Relevant finding | Limitation |
|---|---|---|
| MetaQuotes, [OrderCalcProfit](https://www.mql5.com/en/docs/trading/ordercalcprofit) | Pre-evaluates a BUY/SELL price move for a symbol and volume; returns estimated P/L in the current account currency and may fail. The documentation cautions that results depend on factors and market conditions. | It is an estimate at supplied prices, not a fill guarantee; it does not provide a future slippage, spread-change, swap, or commission guarantee. |
| MetaQuotes, [OrderCalcMargin](https://www.mql5.com/en/docs/trading/ordercalcmargin) | Separately estimates required margin for a proposed operation. | Margin is collateral usage, not stop-loss risk; it is not used to derive the risk volume. |
| MetaQuotes, [SymbolInfoDouble](https://www.mql5.com/en/docs/marketinformation/symbolinfodouble) | Retrieves double-valued symbol properties, including tick size/value, contract size, and min/max/step volume. Its boolean overload reports retrieval success. | A successful property read does not independently prove a position P/L model; some fields can be zero or not useful for a particular calculation mode. |
| MetaQuotes, [symbol properties](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants) and [SymbolInfoInteger](https://www.mql5.com/en/docs/marketinformation/symbolinfointeger) | Exposes `SYMBOL_TRADE_CALC_MODE`, digits, tick-value profit/loss variants, volume bounds, and volume step. | The server's current values are authoritative for the current terminal/account; static assumptions can become stale. |
| MetaQuotes, [SymbolInfoString](https://www.mql5.com/en/docs/marketinformation/symbolinfostring) | Exposes symbol profit and margin currencies; account-independent symbol strings can be reported with the other terms. | Currency labels do not themselves perform a conversion. `OrderCalcProfit` supplies account-currency P/L conversion for the current account conditions. |
| MetaQuotes, [account properties](https://www.mql5.com/en/docs/constants/environment_state/accountinformation) | `ACCOUNT_BALANCE` and `ACCOUNT_EQUITY` are distinct values in deposit currency; account currency is separately available. | Account values change with account state. They are not reproducible fixtures unless recorded or supplied explicitly. |
| MetaQuotes, [money-management functions](https://www.mql5.com/en/articles/113) | Discusses why contract size, deposit currency, margin/profit currency, and conversion rates matter to money calculations. | Examples center on conventional instruments; formulas should not be transplanted to a synthetic index without its current calculation properties. |
| Deriv Academy, [Deriv MT5 Market Watch](https://deriv.com/academy/lessons/get-trading-with-deriv-mt5-market-watch) | Deriv directs users to the instrument's MT5 Specification to inspect contract size, tick value, swap and other terms. | It does not publish a stable V75 value table in this guide. |
| Deriv community, [volume constraints in MT5](https://community.deriv.com/t/correlation-between-volume-and-trades-in-mt5/30846) | A Deriv administrator says volume must respect the instrument's minimum and maximum and explains how to read the live Symbol Specification. | Dated community guidance, not current instrument values or the official contract formula. |
| Deriv, [Volatility Indices](https://deriv.com/derived-indices/volatility-indices) | Volatility indices are derived products designed around published volatility levels; they are not ordinary underlying assets. | Marketing description is not an MT5 P/L or volume specification. |
| Deriv, [Key Information Document: Volatility Indices](https://docs.deriv.com/regulatory/kid/kid_deriv_volatility.pdf) | Describes synthetic-index CFDs, bid/sell spread effects, indicative product scenarios, and cumulative risk from multiple positions; its example is V75 (1s). | The illustrated contract and cost assumptions are not a current specification for the exact `Volatility 75 Index` symbol/account under test. |
| J. L. Kelly Jr., “A New Interpretation of Information Rate” (1956), [Bell System Technical Journal](https://doi.org/10.1002/j.1538-7305.1956.tb03809.x) | Establishes a long-run log-growth betting criterion under its probability/payoff assumptions. | It does not derive or endorse the project's 1% setting; no win probability or edge is assumed here. |
| E. Busseti, E. K. Ryu, S. Boyd, “Risk-Constrained Kelly Gambling” (2016), [Journal of Investing / Stanford paper](https://stanford.edu/~boyd/papers/kelly.html) | Treats drawdown probability as a separate constraint from growth maximization and discusses the trade-off. | It is a portfolio/betting framework, not an instrument-level stop-volume calculator or evidence that a particular risk percentage is safe. |

## Findings and competing approaches

### Instrument loss calculation

The generic formula `price distance × tick value × lots / tick size` depends on the broker's calculation mode, side, account-currency conversion, and the meaning/currentness of tick values. MetaQuotes exposes separate profit and loss tick values, while the single `SYMBOL_TRADE_TICK_VALUE` is the profit tick value in its property definitions. Contract size alone is not enough to infer V75 account-currency P/L safely.

Chosen method: use `OrderCalcProfit()` for the proposed direction, supplied entry/stop/target prices, and volume. The adapter obtains a one-lot stop and target estimate for pure sizing, then rechecks the selected volume through `OrderCalcProfit()` before returning a valid result. This delegates symbol calculation mode and current conversion to MT5. Tick size/value, contract size, currencies, digits, calculation mode, and volume constraints remain captured as diagnostics and validated context. Margin is a separate diagnostic and is not treated as loss risk.

### Capital basis

Balance is realized account value and remains unchanged by open floating P/L. Equity reflects floating P/L as well as balance. With equity as reference, an open drawdown reduces the next setup's dollar budget; with balance, it does not until realized. Equity is selected for the EA's 1% basis because it responds to current account drawdown. The user confirmed this choice on 2026-12-23. This is a policy basis, not a claim that 1% prevents ruin.

Fixed-fraction risk is a sizing rule: for capital `C` and risk percentage `r`, the nominal budget is `B = C × r / 100`. Kelly growth optimization needs an estimated outcome distribution and edge and can entail material drawdown; neither is supplied, and the project does not use a Kelly-derived fraction. A maximum of three simultaneous initial setups limits count, not portfolio correlation. Three individually valid 1% stop estimates can amount to roughly 3% of the reference equity before gaps, costs, slippage, or estimation error.

### Cost and execution assumptions

The calculator receives nominal entry, stop and target plus two explicit price-unit buffers:

- adverse entry buffer: shifts a BUY entry upward and a SELL entry downward;
- adverse exit buffer: shifts a BUY stop/target downward and a SELL stop/target upward.

The buffers can encode spread/slippage assumptions when the nominal levels are chart/reference prices. If the caller already supplies executable-side prices with the desired spread included, it must not apply the same spread twice. An explicit additional round-trip cost per lot, in account currency, covers non-price costs the caller chooses to model. It defaults to zero only as “not supplied”; the result must label this limitation. `OrderCalcProfit` does not turn hypothetical prices into guaranteed fills.

## Mathematical specification

For direction sign `d` (`+1` BUY, `-1` SELL), nominal prices `E`, `S`, and `T`, and nonnegative entry/exit buffers `b_e`, `b_x` in instrument price units:

```text
effective_entry  = E + d × b_e
effective_stop   = S - d × b_x
effective_target = T - d × b_x
```

Validation first requires `S < E < T` for BUY and `T < E < S` for SELL, then requires the adjusted prices to retain those directions. All prices and capital inputs must be finite and positive; buffers and additional costs must be finite and nonnegative.

Let `P_stop(1)` and `P_target(1)` be the account-currency results from `OrderCalcProfit` for one lot at effective prices. Require `P_stop(1) < 0` and `P_target(1) > 0`. With extra round-trip cost `k` per lot:

```text
one_lot_loss    = -P_stop(1) + k
one_lot_reward  =  P_target(1) - k
risk_budget     = reference_equity × 1 / 100
raw_volume      = risk_budget / one_lot_loss
```

The calculator floors to a valid volume grid; it never rounds up to reach the risk budget. The grid is anchored at `volume_min`: `volume = volume_min + floor((candidate - volume_min)/volume_step) × volume_step`, bounded by the largest grid point not exceeding `volume_max`. If minimum volume's estimated loss exceeds the budget, reject with `MIN_VOLUME_EXCEEDS_RISK`. If raw sizing exceeds the maximum, safely cap at the greatest valid volume no higher than maximum and report `MAX_VOLUME_CAPPED`; the cap does not imply the budget is fully utilized.

For the chosen volume, the adapter calls `OrderCalcProfit` again at the effective stop and target. It records gross target P/L, explicit modeled cost, net reward and stop loss separately. Final fields are:

```text
estimated_loss       = -P_stop(volume) + k × volume, when P_stop(volume) < 0
gross_estimated_reward = P_target(volume)
estimated_cost       = k × volume
estimated_reward     = gross_estimated_reward - estimated_cost
actual_risk_percent  = 100 × estimated_loss / reference_equity
reward_to_risk       = estimated_reward / estimated_loss
```

If the final loss exceeds the budget, reduce volume by one step and recalculate until it is within budget or below the minimum; reject if no permitted volume fits. Invalid/zero loss or nonpositive net target reward has a reason code, not a zero-valued “success”. These values remain estimates at supplied prices.

## Architecture and interfaces

- `RiskTypes.mqh`: direction, capital-basis, reason/status enums, symbol specification, request, and result structures.
- `RiskCalculator.mqh`: pure deterministic validation, capacity check, price-buffer adjustment, risk budget, safe volume-grid flooring, and estimate finalization. It receives monetary one-lot P/L fixtures from its caller and has no terminal/event or execution dependency.
- `InstrumentRiskContext.mqh`: reads and validates the actual symbol/account properties and calls `OrderCalcProfit`; it never calls an order submission API. Runtime data is passed into the pure calculator.
- EA integration: uses `InpRiskPercent=1.0`, `InpMaxActiveSetups=3`, and `ACCOUNT_EQUITY` basis. The future setup manager supplies active-slot count and price/cost assumptions. M3 does not implement the M8 ledger or create signals.

Reason codes include success, invalid direction/capital/percent/prices/stop/target/specification, profit calculation failure, non-loss stop, non-profit target, minimum volume exceeds budget, invalid volume grid, risk exceeds budget, nonpositive reward after cost, and setup capacity reached.

## Test plan and acceptance

Pure fixtures must cover BUY/SELL; price buffers; `C × 1%`; one-lot stop loss; raw and step-floored volume; min rejection; max cap; actual risk and target reward; RR; floating boundaries; nonfinite/zero/negative inputs; bad stop/target direction; missing specs; and active counts 0, 1, 2, 3, and >3. A separate MT5 self-test must print current V75 specification values without account identifiers, test BUY and SELL `OrderCalcProfit` sign and account-currency behavior, compare one-lot and selected-volume results, and optionally report `OrderCalcMargin` as a distinct value. No order is submitted.

Acceptance requires automated tests and active-terminal self-test evidence, with the symbol properties and account currency captured but no account identity or credentials. This document was initially drafted before runtime evidence; the final user-reported runtime acceptance is recorded below.

## Implementation and verification status

The following local implementation now exists:

- `MQL5/Include/PULSE75/RiskTypes.mqh` defines request, instrument specification, result, direction, basis and reason types.
- `MQL5/Include/PULSE75/RiskCalculator.mqh` implements validation, price-buffer adjustment, budget calculation, safe grid flooring, minimum-volume rejection, maximum-volume capping and capacity checking.
- `MQL5/Include/PULSE75/InstrumentRiskContext.mqh` reads symbol/account properties and uses `OrderCalcProfit()` for one-lot sizing and selected-volume verification.
- The EA loads and reports risk context in initialization. It remains signal-only and does not calculate from a signal or submit an order.
- `MQL5/Scripts/PULSE75_TestRisk.mq5` contains pure fixtures and live symbol/P&L checks. Its live part reports symbol/account currency, not account identity.

At the initial implementation review, the Python validator suite passed 16/16 and syntax compilation passed, while MQL runtime verification was pending. Later Python risk-reference tests and user-reported active-terminal evidence are recorded below.

## Remaining limitations

`OrderCalcProfit()` estimates the supplied hypothetical prices under current terminal/account conditions. It cannot guarantee execution, future conversion rates, spread, slippage, commissions, swaps, gaps or stop fills. Additional price buffers and per-lot round-trip costs are caller assumptions; this implementation's test request sets them to zero, which means costs are omitted. Equity-based 1% is a selected policy, not a validated optimal fraction. Three active setups are a count ceiling only and do not constrain correlated aggregate loss. M8 must own lifecycle and slot tracking.

## Failure investigation — user-reported MT5 run (2026-12-24)

The first reported run produced 32 checks and 6 failures. Source tracing found the following; the corrected source was subsequently accepted in the 43/0 runtime run below:

1. **Estimated loss assertion:** the test first calculated the fixture with a one-lot stop loss of 3, producing a 3.33 floored volume, then reused that result while asserting the prior loss of 10. The assertion read `r.estimated_loss` after the fixture had been overwritten. The test now recalculates the original -2/+6 fixture before checking its loss/reward/R:R.
2. **Estimated reward assertion:** same overwritten fixture; its target reward was 6 per lot times the floored 3.33 volume, not the expected 30. The original fixture is restored before all three assertions.
3. **Reward-to-risk assertion:** same overwritten fixture; its ratio was 2 for the -3/+6 step test, not the earlier fixture's 3. The original fixture is recalculated before checking.
4. **Live BUY signs:** the old check was `ok1 && ok2 && p_buy_stop<0 && p_buy_target>0`, using a one-tick price move and logging only two decimal places. The output cannot reveal whether the call failed or raw P/L was zero/wrong-signed. The revised script records each return, `GetLastError()`, full price context, and raw value to 12 decimal places. Its diagnostic distance is based on the actual tick size, tick value, and minimum volume, targeting at least $0.01 for display distinguishability; this is not a minimum risk rule.
5. **Live SELL signs:** same issue for `ok3 && ok4 && p_sell_stop<0 && p_sell_target>0`. The revised log records SELL stop/target calls independently and together at high precision.
6. **Live BUY sizing:** the adapter's `reward<=0.0` branch returned `P75_RISK_NONPOSITIVE_REWARD` without replacing the provisional one-lot reward/R:R fields. Thus the result could contain a zero displayed reward, stale ratio 2.0000, and invalid status at once. With zero explicit cost, the branch proves selected-volume `OrderCalcProfit` target P/L was nonpositive; the old two-decimal log did not distinguish exact zero from negative. The revised adapter writes final selected-volume loss, gross reward, cost, net reward, actual risk percentage, and R:R before validation, sets R:R to zero on invalid reward, and keeps monetary comparisons at full precision. The subsequent user-reported 43/0 run verified the correction.

The result now distinguishes `gross_estimated_reward`, explicit `estimated_cost`, and net `estimated_reward`. Pure test capital is fixed at USD 1,000 (plus a dedicated USD 0.12 sub-cent fixture); the live section reads and reports actual account equity and its 1% budget. The Python reference regression suite covers simulated capital, flooring, sub-cent arithmetic, cost/net reward, cap/min rules, and invalid/zero P/L contexts; it is an arithmetic oracle, not a replacement for executing the MQL5 test. No cent-level minimum risk rule was added. `NormalizeDouble(..., 8)` remains only in volume-grid normalization, not monetary calculations.


## Final runtime acceptance — 2026-12-24

The user reports the revised `PULSE75_TestRisk.mq5` completed in the active MT5 terminal on `Volatility 75 Index`, M15, with **43 checks and 0 failures**. No orders were submitted. The evidence is user-provided; no account login/name or credentials are included.

| Runtime observation | Result |
|---|---|
| Account currency | USD |
| Symbol digits / calculation mode | 2 / 4 |
| Tick size / tick value | 0.01 / 0.0001 |
| Contract size | 1.0 |
| Volume min / max / step | 0.01 / 15.0 / 0.001 |
| Profit / margin currency | USD / USD |
| BUY stop / target `OrderCalcProfit` | -1.00 / +1.00 USD; both returned true, error 0 |
| SELL stop / target `OrderCalcProfit` | -1.00 / +1.00 USD; both returned true, error 0 |
| Invalid-symbol negative test | `P75_M3_INVALID_SYMBOL`; returned false, error 4758 as expected |
| Account equity / risk rate / budget | USD 0.12 / 1% / USD 0.0012 |
| Raw volume / minimum permitted volume | 0.000200333890 / 0.01 |
| Estimated loss at minimum volume | Approximately USD 0.06, or 50% of equity |
| Correct risk outcome | Invalid, `MIN_VOLUME_EXCEEDS_RISK` |

The minimum-volume rejection is a successful safety result: the smallest allowed volume would risk about fifty times the permitted USD 0.0012 budget. It is not a calculation failure. Equity remains the selected capital basis, and no minimum risk amount was introduced. The sizing calculation relies on `OrderCalcProfit()`; tick value remains captured symbol context rather than an assumed generic Forex formula. The separate MetaEditor error/warning count was not included in the supplied runtime summary, so none is claimed here.

M3 is runtime-accepted on this evidence. The Python arithmetic oracle remains distinct from the MT5 run: `tests/test_risk_reference.py` covers deterministic arithmetic, while the 43-check terminal run verifies the compiled MQL5 script and live V75 calculations. M2 source and behavior are unchanged. M4 has not started.
