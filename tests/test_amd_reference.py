"""Independent behavioral reference for the M5 AMD price-pattern specification.

This module does not execute the MQL5 implementation.
"""

import unittest


UNKNOWN = "unknown"
RANGE_CANDIDATE = "range_candidate"
ACCUMULATION = "accumulation"
SWEEP_CANDIDATE = "sweep_candidate"
MANIPULATION = "manipulation"
DIST_CANDIDATE = "distribution_candidate"
DISTRIBUTION = "distribution"
INVALIDATED = "invalidated"
EXPIRED = "expired"


def build_range(swings, tick):
    if len(swings) < 4:
        return None
    latest = swings[-4:]
    if any(latest[i]["direction"] == latest[i - 1]["direction"] for i in range(1, 4)):
        return None
    highs = [item for item in latest if item["direction"] == "high"]
    lows = [item for item in latest if item["direction"] == "low"]
    if len(highs) != 2 or len(lows) != 2:
        return None
    high = max(item["price"] for item in highs)
    low = min(item["price"] for item in lows)
    if high - low <= tick / 2:
        return None
    return {
        "high": high,
        "low": low,
        "start": min(item["pivot"] for item in latest),
        "fourth_confirm": latest[-1]["confirm"],
        "swing_ids": tuple(item["id"] for item in latest),
    }


def wilder_atr14(candles, period=4):
    if len(candles) < 15:
        return None
    if any(
        current["time"] - previous["time"] != period
        for previous, current in zip(candles, candles[1:])
    ):
        return None
    tr = []
    for index in range(1, len(candles)):
        current, previous = candles[index], candles[index - 1]
        tr.append(max(
            current["high"] - current["low"],
            abs(current["high"] - previous["close"]),
            abs(current["low"] - previous["close"]),
        ))
    atr = sum(tr[:14]) / 14
    for value in tr[14:]:
        atr = (13 * atr + value) / 14
    return atr


class AmdReference:
    def __init__(self, tick=1.0, period=4):
        self.tick = tick
        self.period = period
        self.candles = []
        self.swings = []
        self.state = UNKNOWN
        self.direction = None
        self.range = None
        self.events = []
        self.sequence_count = 0
        self.terminal_time = None
        self.age = 0
        self.expiry = 0
        self.sweep_time = None
        self.sweep_extreme = None
        self.reclaim_time = None
        self.bos = None
        self.break_time = None

    def transition(self, state, reason, candle, price=None):
        if self.state == DISTRIBUTION:
            return
        if self.state == state:
            return
        previous = self.state
        self.state = state
        self.events.append((self.sequence_count, previous, state, reason, candle["time"], price))
        if state in (INVALIDATED, EXPIRED):
            self.terminal_time = candle["time"]

    def inside(self, close):
        tol = self.tick / 2
        return self.range["low"] + tol < close < self.range["high"] - tol

    def beyond_high(self, close):
        return close > self.range["high"] + self.tick / 2

    def beyond_low(self, close):
        return close < self.range["low"] - self.tick / 2

    def feed(self, candle, swing_events=(), bos_events=(), bias=UNKNOWN, pending=False):
        if self.candles and candle["time"] <= self.candles[-1]["time"]:
            return False
        if self.candles and candle["time"] - self.candles[-1]["time"] != self.period:
            self.candles.append(candle)
            self.transition(INVALIDATED, "data_gap", candle)
            return True
        had_active = self.state in (ACCUMULATION, SWEEP_CANDIDATE, MANIPULATION, DIST_CANDIDATE)
        self.candles.append(candle)
        self.swings.extend(event for event in swing_events if event["confirm"] <= candle["time"])
        if had_active:
            self.age += 1

        if self.state in (UNKNOWN, INVALIDATED, EXPIRED):
            candidate = build_range(self.swings, self.tick)
            if candidate is None or bias != UNKNOWN or pending:
                return True
            if self.terminal_time is not None and any(
                swing["confirm"] <= self.terminal_time for swing in self.swings[-4:]
            ):
                return True
            if candle["time"] < candidate["fourth_confirm"]:
                return True
            relevant = [bar for bar in self.candles if candidate["start"] <= bar["time"] <= candle["time"]]
            if not relevant or relevant[0]["time"] != candidate["start"] or relevant[-1]["time"] != candle["time"]:
                return True
            if any(b["time"] - a["time"] != self.period for a, b in zip(relevant, relevant[1:])):
                return True
            tol = self.tick / 2
            if any(not candidate["low"] - tol <= bar["close"] <= candidate["high"] + tol for bar in relevant):
                return True
            self.sequence_count += 1
            self.range = candidate
            self.expiry = len(relevant)
            self.age = 0
            self.direction = None
            self.sweep_time = self.sweep_extreme = self.reclaim_time = self.bos = self.break_time = None
            self.transition(RANGE_CANDIDATE, "four_confirmed_swings", candle)
            self.transition(ACCUMULATION, "contained_range", candle)
        elif self.state == ACCUMULATION:
            up = candle["high"] >= self.range["high"] + self.tick
            down = candle["low"] <= self.range["low"] - self.tick
            if up and down:
                self.transition(INVALIDATED, "double_sweep", candle)
            elif up or down:
                self.direction = "bearish" if up else "bullish"
                self.sweep_time = candle["time"]
                self.sweep_extreme = candle["high"] if up else candle["low"]
                self.transition(SWEEP_CANDIDATE, "sweep", candle, self.sweep_extreme)
                if self.inside(candle["close"]):
                    self.reclaim_time = candle["time"]
                    self.transition(MANIPULATION, "reclaim", candle, candle["close"])
            elif self.beyond_high(candle["close"]) or self.beyond_low(candle["close"]):
                self.transition(INVALIDATED, "breakout_without_manipulation", candle, candle["close"])
        elif self.state == SWEEP_CANDIDATE:
            opposite_sweep = (
                candle["high"] >= self.range["high"] + self.tick
                if self.direction == "bullish"
                else candle["low"] <= self.range["low"] - self.tick
            )
            if opposite_sweep:
                self.transition(INVALIDATED, "double_sweep", candle)
            elif self.inside(candle["close"]):
                self.reclaim_time = candle["time"]
                self.transition(MANIPULATION, "reclaim", candle, candle["close"])
            else:
                self.transition(INVALIDATED, "sweep_not_reclaimed", candle, candle["close"])
        elif self.state == MANIPULATION:
            for event in bos_events:
                aligned = (self.direction == "bullish" and event["direction"] == "bullish") or (
                    self.direction == "bearish" and event["direction"] == "bearish"
                )
                if (
                    aligned
                    and event.get("symbol", "AMD_TEST") == "AMD_TEST"
                    and event.get("timeframe", "H4") == "H4"
                    and self.reclaim_time <= event["time"] <= candle["time"]
                ):
                    self.bos = event
            expected = self.beyond_high(candle["close"]) if self.direction == "bullish" else self.beyond_low(candle["close"])
            wrong = self.beyond_low(candle["close"]) if self.direction == "bullish" else self.beyond_high(candle["close"])
            if wrong:
                self.transition(INVALIDATED, "wrong_side_break", candle, candle["close"])
            elif expected:
                if self.bos is None or self.bos["time"] > candle["time"]:
                    self.transition(INVALIDATED, "m4_bos_missing", candle, candle["close"])
                else:
                    self.break_time = candle["time"]
                    self.transition(DIST_CANDIDATE, "distribution_break", candle, candle["close"])
        elif self.state == DIST_CANDIDATE:
            follows = self.beyond_high(candle["close"]) if self.direction == "bullish" else self.beyond_low(candle["close"])
            if follows:
                self.transition(DISTRIBUTION, "follow_through", candle, candle["close"])
            else:
                self.transition(INVALIDATED, "failed_follow_through", candle, candle["close"])

        if self.state in (ACCUMULATION, MANIPULATION, DIST_CANDIDATE) and self.age >= self.expiry:
            self.transition(EXPIRED, "sequence_expired", candle)
        return True


def h4_candle(index, high=106, low=94, close=100, period=4):
    return {"time": index * period, "high": high, "low": low, "close": close}


def range_swings():
    return [
        {"id": "L2", "direction": "low", "price": 90, "pivot": 2 * 4, "confirm": 4 * 4},
        {"id": "H3", "direction": "high", "price": 110, "pivot": 3 * 4, "confirm": 5 * 4},
        {"id": "L6", "direction": "low", "price": 92, "pivot": 6 * 4, "confirm": 8 * 4},
        {"id": "H7", "direction": "high", "price": 108, "pivot": 7 * 4, "confirm": 9 * 4},
    ]


def make_range_machine(machine=None, bias=UNKNOWN, pending=False):
    machine = machine or AmdReference()
    swings = range_swings()
    for index in range(10):
        confirmed = [s for s in swings if s["confirm"] == index * 4]
        machine.feed(h4_candle(index), swing_events=confirmed, bias=bias if index == 9 else UNKNOWN, pending=pending if index == 9 else False)
    return machine


class AMDReferenceTests(unittest.TestCase):
    def test_range_waits_for_four_alternating_m4_swings_and_close_containment(self):
        machine = AmdReference()
        make_range_machine(machine)
        self.assertEqual(machine.state, ACCUMULATION)
        self.assertEqual((machine.range["low"], machine.range["high"]), (90, 110))
        self.assertEqual(machine.expiry, 8)
        self.assertEqual([event[2] for event in machine.events], [RANGE_CANDIDATE, ACCUMULATION])

    def test_range_width_must_be_positive_and_volatility_metric_has_warmup(self):
        swings = range_swings()
        flat = [dict(item) for item in swings]
        flat[0]["price"] = 100
        flat[2]["price"] = 100
        flat[1]["price"] = 100.2
        flat[3]["price"] = 100.2
        self.assertIsNone(build_range(flat, tick=1.0))
        self.assertIsNone(wilder_atr14([h4_candle(i) for i in range(14)]))
        bars = [h4_candle(i, high=10 + i, low=9, close=9.5) for i in range(15)]
        self.assertIsNotNone(wilder_atr14(bars))
        bars[7]["time"] += 1
        self.assertIsNone(wilder_atr14(bars))

    def test_directional_or_transition_pending_context_does_not_confirm_accumulation(self):
        trending = make_range_machine(bias="bullish")
        pending = make_range_machine(pending=True)
        self.assertEqual(trending.state, UNKNOWN)
        self.assertEqual(pending.state, UNKNOWN)

    def test_bullish_price_pattern_requires_downside_sweep_reclaim_bos_and_follow_through(self):
        machine = make_range_machine()
        machine.feed(h4_candle(10, high=105, low=89, close=91))
        self.assertEqual(machine.state, MANIPULATION)
        self.assertEqual(machine.direction, "bullish")
        machine.feed(h4_candle(11), bos_events=[{"direction": "bullish", "time": 44, "id": "BOS-H"}])
        machine.feed(h4_candle(12, high=112, low=100, close=111))
        self.assertEqual(machine.state, DIST_CANDIDATE)
        machine.feed(h4_candle(13, high=113, low=101, close=112))
        self.assertEqual(machine.state, DISTRIBUTION)
        self.assertEqual(machine.break_time, 48)

    def test_bos_must_be_same_symbol_timeframe_and_not_future_dated(self):
        invalid_events = (
            {"direction": "bullish", "time": 44, "id": "wrong-symbol", "symbol": "OTHER"},
            {"direction": "bullish", "time": 44, "id": "wrong-timeframe", "timeframe": "M15"},
            {"direction": "bullish", "time": 52, "id": "future"},
        )
        for event in invalid_events:
            machine = make_range_machine()
            machine.feed(h4_candle(10, high=105, low=89, close=91))
            machine.feed(h4_candle(11), bos_events=[event])
            machine.feed(h4_candle(12, high=112, low=100, close=111))
            self.assertEqual((machine.state, machine.events[-1][3]), (INVALIDATED, "m4_bos_missing"))

    def test_bearish_price_pattern_is_symmetric(self):
        machine = make_range_machine()
        machine.feed(h4_candle(10, high=111, low=95, close=109))
        self.assertEqual((machine.state, machine.direction), (MANIPULATION, "bearish"))
        machine.feed(h4_candle(11), bos_events=[{"direction": "bearish", "time": 44, "id": "BOS-L"}])
        machine.feed(h4_candle(12, high=100, low=88, close=89))
        self.assertEqual(machine.state, DIST_CANDIDATE)
        machine.feed(h4_candle(13, high=99, low=87, close=88))
        self.assertEqual(machine.state, DISTRIBUTION)

    def test_wick_sweep_requires_same_or_next_bar_close_reclaim(self):
        machine = make_range_machine()
        machine.feed(h4_candle(10, high=105, low=89, close=89))
        self.assertEqual(machine.state, SWEEP_CANDIDATE)
        machine.feed(h4_candle(11, high=105, low=89, close=90))
        self.assertEqual(machine.state, INVALIDATED)

    def test_opposite_boundary_sweep_during_reclaim_window_is_ambiguous(self):
        machine = make_range_machine()
        machine.feed(h4_candle(10, high=105, low=89, close=89))
        machine.feed(h4_candle(11, high=111, low=94, close=100))
        self.assertEqual((machine.state, machine.events[-1][3]), (INVALIDATED, "double_sweep"))

    def test_plain_breakout_and_double_sweep_are_not_amd(self):
        plain = make_range_machine()
        plain.feed(h4_candle(10, high=110.7, low=100, close=110.6))
        self.assertEqual((plain.state, plain.events[-1][3]), (INVALIDATED, "breakout_without_manipulation"))
        double = make_range_machine()
        double.feed(h4_candle(10, high=111, low=89, close=100))
        self.assertEqual((double.state, double.events[-1][3]), (INVALIDATED, "double_sweep"))

    def test_missing_or_misaligned_m4_bos_rejects_distribution(self):
        machine = make_range_machine()
        machine.feed(h4_candle(10, high=105, low=89, close=91))
        machine.feed(h4_candle(11))
        machine.feed(h4_candle(12, high=112, low=100, close=111))
        self.assertEqual((machine.state, machine.events[-1][3]), (INVALIDATED, "m4_bos_missing"))

    def test_failed_follow_through_invalidates_candidate(self):
        machine = make_range_machine()
        machine.feed(h4_candle(10, high=105, low=89, close=91))
        machine.feed(h4_candle(11), bos_events=[{"direction": "bullish", "time": 44, "id": "BOS-H"}])
        machine.feed(h4_candle(12, high=112, low=100, close=111))
        machine.feed(h4_candle(13, high=109, low=94, close=109))
        self.assertEqual((machine.state, machine.events[-1][3]), (INVALIDATED, "failed_follow_through"))

    def test_range_expiry_uses_observed_formation_duration(self):
        machine = make_range_machine()
        for index in range(10, 18):
            machine.feed(h4_candle(index))
        self.assertEqual((machine.state, machine.expiry), (EXPIRED, 8))

    def test_data_gap_and_out_of_order_input_are_explicit(self):
        gap = make_range_machine()
        self.assertTrue(gap.feed(h4_candle(11)))
        self.assertEqual((gap.state, gap.events[-1][3]), (INVALIDATED, "data_gap"))
        out_of_order = make_range_machine()
        self.assertFalse(out_of_order.feed(h4_candle(9)))
        self.assertEqual(out_of_order.state, ACCUMULATION)

    def test_data_gap_does_not_rewrite_completed_distribution(self):
        machine = make_range_machine()
        machine.feed(h4_candle(10, high=105, low=89, close=91))
        machine.feed(h4_candle(11), bos_events=[{"direction": "bullish", "time": 44, "id": "BOS-H"}])
        machine.feed(h4_candle(12, high=112, low=100, close=111))
        machine.feed(h4_candle(13, high=113, low=101, close=112))
        event_count = len(machine.events)
        machine.feed(h4_candle(15))
        self.assertEqual(machine.state, DISTRIBUTION)
        self.assertEqual(len(machine.events), event_count)

    def test_duplicate_swing_and_duplicate_bar_do_not_duplicate_events(self):
        machine = make_range_machine()
        event_count = len(machine.events)
        self.assertFalse(machine.feed(h4_candle(9)))
        self.assertEqual(len(machine.events), event_count)

    def test_instances_keep_timeframe_state_independent(self):
        h4 = make_range_machine()
        h1 = AmdReference(period=1)
        self.assertEqual(h4.state, ACCUMULATION)
        self.assertEqual(h1.state, UNKNOWN)
        h1.feed({"time": 0, "high": 10, "low": 9, "close": 9.5})
        self.assertEqual(h4.state, ACCUMULATION)


if __name__ == "__main__":
    unittest.main()
