# Next session

## Objective

Finish the M1 evidence gate without changing EA behavior, then begin M0 data reconnaissance.

## First action

Compile `MQL5/Experts/Pulse75.mq5` in the active MetaEditor and record the compiler result. Follow all steps in `TESTING.md` to deploy that exact build to the active terminal, attach it to `Volatility 75 Index` M15, and observe a new M15 candle in the Experts log.

## After M1 evidence

Inspect MT5 history availability for W1, D1, H4, H1, and M15. Record first/last timestamps and counts, note terminal/server timestamp conventions, and identify gaps without assuming that returned history is complete. Then choose the smallest exporter implementation and test plan.

## Constraints

- Preserve the current EA source and keep it signal-only.
- Do not start AMD implementation.
- Do not commit `.ex5`, secrets, logs, or market datasets.
- Do not create a remote or push without explicit approval.
