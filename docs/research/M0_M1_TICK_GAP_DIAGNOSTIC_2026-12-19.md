# M1 tick-gap diagnostic — 2026-12-19

## Method

The standalone `MQL5/Scripts/PULSE75_DiagnoseM1Gaps.mq5` diagnostic used `CopyTicksRange` with `COPY_TICKS_ALL` for `Volatility 75 Index`. Its inclusive millisecond ranges were derived from the anomalous M1 CSV intervals. Returned ticks were checked for nondecreasing timestamps and grouped by `tick.time_msc` into minute buckets, including buckets with no returned ticks.

The diagnostic compiled in MetaEditor with 0 errors and 0 warnings and ran successfully in the active MT5 terminal. The results below are the runtime evidence supplied for this investigation. Timestamps are recorded as raw MT5 tick epoch milliseconds; no timezone conversion or offset was applied.

## Results

| Gap | Reported missing M1 interval | Requested inclusive range (epoch ms) | CopyTicksRange / error / attempts | Returned ticks | Populated minute buckets | Ticks in missing interval | Last tick before / first tick after (epoch ms) |
|---|---|---|---:|---:|---:|---:|---|
| GAP1 | 2026-12-06 02:11 | 1796522940000–1796523239999 | 82 / 0 / 1 | 82 | 4 | 0 | 1796523020058 / 1796523158184 |
| GAP2 | 2026-12-13 01:20–01:25 | 1797124680000–1797125279999 | 93 / 0 / 1 | 93 | 4 | 0 | 1797124770056 / 1797125188766 |

Both requests returned ordered timestamps within their requested ranges. In the MT5 tick history returned for these requests, no ticks were observed in the reported missing minute interval(s). The neighboring observations bracket each gap in the raw epoch representation.

## Interpretation and limits

Classify these as **observed missing tick-history intervals in the MT5 data returned by these requests**. The successful calls and zero returned ticks within the gap intervals do not prove that the broker never generated ticks there. The diagnostic cannot establish broker-side archive completeness or explain why no ticks were returned. It also makes no timezone alignment assumption and does not independently validate M1 bar generation or aggregation.

The paginated OHLC exporter and H4 checkpoint/resume runtime validation were subsequently completed; see [the M0 export report](M0_V75_EXPORT_2026-12-19.md). The tick-gap results remain limited to ticks returned by MT5 and do not establish whether the broker generated ticks in the intervals.
