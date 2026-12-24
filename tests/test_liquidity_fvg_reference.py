"""Independent deterministic oracle for M6 liquidity and FVG conventions."""

from dataclasses import dataclass
import unittest


@dataclass
class Level:
    side: str
    low: float
    high: float
    known_at: int
    members: tuple
    state: str = "ACTIVE"
    pending_age: int = 0

    @property
    def boundary(self):
        return self.high if self.side in ("BSL", "EQH") else self.low


def add_swing(levels, side, price, confirmed_at, ident, tick=0.01, tolerance_ticks=1):
    if any(ident in level.members for level in levels):
        return None
    high_side = side in ("BSL", "EQH")
    choices = []
    for index, level in enumerate(levels):
        if level.state != "ACTIVE" or (level.side in ("BSL", "EQH")) != high_side:
            continue
        low, high = min(level.low, price), max(level.high, price)
        span = high - low
        if span <= tolerance_ticks * tick + tick * 1e-10:
            choices.append((span, level.members[0], index, low, high))
    if choices:
        _, _, index, low, high = min(choices)
        level = levels[index]
        level.low, level.high = low, high
        level.known_at = max(level.known_at, confirmed_at)
        level.members += (ident,)
        if len(level.members) >= 2:
            level.side = "EQH" if high_side else "EQL"
        return level
    level = Level("BSL" if high_side else "SSL", price, price, confirmed_at, (ident,))
    levels.append(level)
    return level


def process_sweep(level, *, high, low, close, timestamp, tick=0.01, penetration_ticks=1, reclaim_bars=1):
    if timestamp <= level.known_at or level.state in ("SWEPT", "BROKEN", "UNAVAILABLE"):
        return []
    upper = level.side in ("BSL", "EQH")
    if level.state == "ACTIVE":
        penetrated = high >= level.boundary + penetration_ticks * tick - tick * 1e-10 if upper else low <= level.boundary - penetration_ticks * tick + tick * 1e-10
        if not penetrated:
            return []
        reclaimed = close < level.boundary - tick / 2 if upper else close > level.boundary + tick / 2
        if reclaimed:
            level.state = "SWEPT"
            return ["SWEEP_CONFIRMED"]
        if reclaim_bars == 0:
            level.state = "BROKEN" if (close > level.boundary + tick / 2 if upper else close < level.boundary - tick / 2) else "ACTIVE"
            return ["LEVEL_BROKEN"] if level.state == "BROKEN" else []
        level.state, level.pending_age = "SWEEP_PENDING", 0
        return ["SWEEP_CANDIDATE"]
    reclaimed = close < level.boundary - tick / 2 if upper else close > level.boundary + tick / 2
    level.pending_age += 1
    if reclaimed:
        level.state = "SWEPT"
        return ["SWEEP_CONFIRMED"]
    if level.pending_age >= reclaim_bars:
        beyond = close > level.boundary + tick / 2 if upper else close < level.boundary - tick / 2
        level.state = "BROKEN" if beyond else "ACTIVE"
        return ["LEVEL_BROKEN"] if beyond else ["SWEEP_CANCELLED"]
    return []


def fvg(first, middle, third, timeframe_seconds, tick=0.01, minimum_ticks=1):
    if middle["time"] - first["time"] != timeframe_seconds or third["time"] - middle["time"] != timeframe_seconds:
        return None
    if third["low"] > first["high"]:
        lower, upper, direction = first["high"], third["low"], "BULLISH"
    elif third["high"] < first["low"]:
        lower, upper, direction = third["high"], first["low"], "BEARISH"
    else:
        return None
    width = upper - lower
    on_grid = all(abs(price / tick - round(price / tick)) <= 1e-7 * max(1, abs(price / tick)) for price in (lower, upper))
    if width <= 0 or width + tick * 1e-10 < minimum_ticks * tick or not on_grid:
        return None
    return {"direction": direction, "lower": lower, "upper": upper, "ce": lower + width / 2,
            "formed_at": third["time"], "state": "ACTIVE"}


def advance_fvg(zone, *, high, low, close, tick=0.01):
    if zone["state"] in ("FILLED", "INVALIDATED", "UNAVAILABLE"):
        return []
    bull = zone["direction"] == "BULLISH"
    events = []
    overlaps = high >= zone["lower"] and low <= zone["upper"]
    if overlaps and zone["state"] == "ACTIVE":
        zone["state"] = "MITIGATED"
        events.append("MITIGATED")
    ce = (high >= zone["lower"] and low <= zone["ce"]) if bull else (low <= zone["upper"] and high >= zone["ce"])
    if ce and zone["state"] in ("ACTIVE", "MITIGATED"):
        zone["state"] = "CE_REACHED"
        events.append("CE_REACHED")
    filled = (high >= zone["lower"] and low <= zone["lower"]) if bull else (low <= zone["upper"] and high >= zone["upper"])
    if filled and zone["state"] in ("ACTIVE", "MITIGATED", "CE_REACHED"):
        zone["state"] = "FILLED"
        events.append("FILLED")
    invalid = close < zone["lower"] - tick / 2 if bull else close > zone["upper"] + tick / 2
    if invalid:
        zone["state"] = "INVALIDATED"
        events.append("INVALIDATED")
    return events


class M6ReferenceTests(unittest.TestCase):
    def test_bsl_ssl_classification_and_stable_ids(self):
        levels = []
        self.assertEqual(add_swing(levels, "BSL", 100.0, 10, "h1").side, "BSL")
        self.assertEqual(add_swing(levels, "SSL", 90.0, 11, "l1").side, "SSL")
        self.assertEqual([level.members for level in levels], [("h1",), ("l1",)])

    def test_eqh_clusters_inside_tolerance_and_uses_outer_high(self):
        levels = []
        add_swing(levels, "BSL", 100.0, 10, "h1")
        clustered = add_swing(levels, "BSL", 100.01, 20, "h2")
        self.assertEqual(clustered.side, "EQH")
        self.assertEqual(clustered.boundary, 100.01)
        self.assertEqual(clustered.known_at, 20)

    def test_clusters_outside_total_span_do_not_chain(self):
        levels = []
        add_swing(levels, "BSL", 100.00, 1, "a")
        add_swing(levels, "BSL", 100.01, 2, "b")
        third = add_swing(levels, "BSL", 100.02, 3, "c")
        self.assertEqual(len(levels), 2)
        self.assertEqual(third.members, ("c",))

    def test_duplicate_swing_does_not_add_member(self):
        levels = []
        add_swing(levels, "BSL", 100.0, 1, "same")
        self.assertIsNone(add_swing(levels, "BSL", 100.0, 2, "same"))
        self.assertEqual(levels[0].members, ("same",))

    def test_new_level_cannot_be_swept_on_confirmation_candle(self):
        level = Level("BSL", 100, 100, 10, ("h",))
        self.assertEqual(process_sweep(level, high=102, low=99, close=99, timestamp=10), [])

    def test_exact_penetration_and_same_candle_reclaim(self):
        level = Level("BSL", 100, 100, 1, ("h",))
        self.assertEqual(process_sweep(level, high=100.01, low=99.9, close=99.99, timestamp=2), ["SWEEP_CONFIRMED"])
        self.assertEqual(level.state, "SWEPT")

    def test_candidate_then_later_reclaim_confirms_once(self):
        level = Level("BSL", 100, 100, 1, ("h",))
        self.assertEqual(process_sweep(level, high=100.02, low=99.9, close=100.01, timestamp=2), ["SWEEP_CANDIDATE"])
        self.assertEqual(process_sweep(level, high=100.01, low=99.8, close=99.98, timestamp=3), ["SWEEP_CONFIRMED"])
        self.assertEqual(process_sweep(level, high=101, low=99, close=99, timestamp=4), [])

    def test_pending_expiry_cancels_or_breaks(self):
        cancel = Level("BSL", 100, 100, 1, ("h",), "SWEEP_PENDING")
        self.assertEqual(process_sweep(cancel, high=100.01, low=99.9, close=100, timestamp=2), ["SWEEP_CANCELLED"])
        broken = Level("BSL", 100, 100, 1, ("h",), "SWEEP_PENDING")
        self.assertEqual(process_sweep(broken, high=100.01, low=99.9, close=100.02, timestamp=2), ["LEVEL_BROKEN"])

    def test_ssl_sweep_uses_opposite_penetration_and_reclaim(self):
        level = Level("SSL", 90, 90, 1, ("l",))
        self.assertEqual(process_sweep(level, high=90.2, low=89.99, close=90.02, timestamp=2), ["SWEEP_CONFIRMED"])

    def test_bullish_fvg_bounds_and_ce(self):
        zone = fvg({"time": 0, "high": 100, "low": 99}, {"time": 60, "high": 102, "low": 100},
                   {"time": 120, "high": 104, "low": 100.02}, 60)
        self.assertEqual((zone["lower"], zone["upper"]), (100, 100.02))
        self.assertAlmostEqual(zone["ce"], 100.01)
        self.assertEqual(zone["direction"], "BULLISH")

    def test_bearish_fvg_bounds_and_ce(self):
        zone = fvg({"time": 0, "high": 101, "low": 100}, {"time": 60, "high": 100, "low": 98},
                   {"time": 120, "high": 99.98, "low": 96}, 60)
        self.assertEqual((zone["lower"], zone["upper"]), (99.98, 100))
        self.assertAlmostEqual(zone["ce"], 99.99)
        self.assertEqual(zone["direction"], "BEARISH")

    def test_zero_width_and_overlap_rejected(self):
        first = {"time": 0, "high": 100, "low": 99}
        self.assertIsNone(fvg(first, {"time": 60}, {"time": 120, "low": 100, "high": 101}, 60))
        self.assertIsNone(fvg(first, {"time": 60}, {"time": 120, "low": 99.5, "high": 101}, 60))

    def test_minimum_width_and_tick_grid_enforced(self):
        self.assertIsNone(fvg({"time": 0, "high": 100, "low": 99}, {"time": 60},
                              {"time": 120, "low": 100.005, "high": 101}, 60))
        self.assertIsNone(fvg({"time": 0, "high": 100, "low": 99}, {"time": 60},
                              {"time": 120, "low": 100.01, "high": 101}, 60, minimum_ticks=2))

    def test_timestamp_gap_rejects_fvg(self):
        self.assertIsNone(fvg({"time": 0, "high": 100, "low": 99}, {"time": 61},
                              {"time": 120, "low": 101, "high": 102}, 60))

    def test_formation_uses_only_closed_third_candle(self):
        # The FVG helper is called only after the caller has marked the third candle closed.
        zone = fvg({"time": 0, "high": 10, "low": 9}, {"time": 60, "high": 11, "low": 10},
                   {"time": 120, "low": 10.02, "high": 11}, 60)
        self.assertEqual(zone["formed_at"], 120)

    def test_fvg_lifecycle_order_on_single_traversal(self):
        zone = {"direction": "BULLISH", "lower": 100, "upper": 101, "ce": 100.5, "state": "ACTIVE"}
        self.assertEqual(advance_fvg(zone, high=101.2, low=99.9, close=99.9),
                         ["MITIGATED", "CE_REACHED", "FILLED", "INVALIDATED"])
        self.assertEqual(zone["state"], "INVALIDATED")

    def test_terminal_fvg_does_not_revert(self):
        zone = {"direction": "BEARISH", "lower": 99, "upper": 100, "ce": 99.5, "state": "FILLED"}
        self.assertEqual(advance_fvg(zone, high=101, low=98, close=100), [])
        self.assertEqual(zone["state"], "FILLED")

    def test_jump_beyond_zone_does_not_claim_mitigation_or_fill(self):
        zone = {"direction": "BULLISH", "lower": 100, "upper": 101, "ce": 100.5, "state": "ACTIVE"}
        self.assertEqual(advance_fvg(zone, high=99.9, low=99.5, close=99.8), ["INVALIDATED"])

    def test_bearish_and_bullish_gap_open_invalidation_without_zone_entry(self):
        fixtures = (
            ({"direction": "BEARISH", "lower": 99.98, "upper": 100.0, "ce": 99.99, "state": "ACTIVE"},
             {"open": 100.02, "high": 100.03, "low": 100.01, "close": 100.02}),
            ({"direction": "BULLISH", "lower": 100.0, "upper": 100.02, "ce": 100.01, "state": "ACTIVE"},
             {"open": 99.98, "high": 99.99, "low": 99.97, "close": 99.98}),
        )
        for zone, candle in fixtures:
            with self.subTest(direction=zone["direction"]):
                # The open and entire high/low range remain beyond the invalidation edge.
                events = advance_fvg(zone, high=candle["high"], low=candle["low"], close=candle["close"])
                self.assertEqual(events, ["INVALIDATED"])
                self.assertEqual(zone["state"], "INVALIDATED")

    def test_bearish_and_bullish_invalidation_after_mitigation(self):
        fixtures = (
            ({"direction": "BEARISH", "lower": 99.98, "upper": 100.0, "ce": 99.99, "state": "ACTIVE"},
             (99.975, 99.985, 99.97, 99.985), (100.02, 100.03, 100.01, 100.02)),
            ({"direction": "BULLISH", "lower": 100.0, "upper": 100.02, "ce": 100.01, "state": "ACTIVE"},
             (100.025, 100.03, 100.015, 100.025), (99.98, 99.99, 99.97, 99.98)),
        )
        for zone, first, invalidating in fixtures:
            with self.subTest(direction=zone["direction"]):
                events = advance_fvg(zone, high=first[1], low=first[2], close=first[3])
                self.assertEqual(events, ["MITIGATED"])
                events += advance_fvg(zone, high=invalidating[1], low=invalidating[2], close=invalidating[3])
                self.assertEqual(events, ["MITIGATED", "INVALIDATED"])
                self.assertEqual(zone["state"], "INVALIDATED")

    def test_bearish_and_bullish_full_traversal_then_invalidation_order(self):
        fixtures = (
            {"direction": "BEARISH", "lower": 99.98, "upper": 100.0, "ce": 99.99, "state": "ACTIVE"},
            {"direction": "BULLISH", "lower": 100.0, "upper": 100.02, "ce": 100.01, "state": "ACTIVE"},
        )
        candles = ((100.03, 99.96, 100.02), (100.04, 99.97, 99.98))
        for zone, (high, low, close) in zip(fixtures, candles):
            with self.subTest(direction=zone["direction"]):
                self.assertEqual(advance_fvg(zone, high=high, low=low, close=close),
                                 ["MITIGATED", "CE_REACHED", "FILLED", "INVALIDATED"])
                self.assertEqual(zone["state"], "INVALIDATED")

    def test_bearish_and_bullish_repeated_invalidation_candle_is_terminal(self):
        fixtures = (
            ({"direction": "BEARISH", "lower": 99.98, "upper": 100.0, "ce": 99.99, "state": "ACTIVE"},
             (100.03, 100.01, 100.02)),
            ({"direction": "BULLISH", "lower": 100.0, "upper": 100.02, "ce": 100.01, "state": "ACTIVE"},
             (99.99, 99.97, 99.98)),
        )
        for zone, (high, low, close) in fixtures:
            with self.subTest(direction=zone["direction"]):
                self.assertEqual(advance_fvg(zone, high=high, low=low, close=close), ["INVALIDATED"])
                self.assertEqual(advance_fvg(zone, high=high, low=low, close=close), [])
                self.assertEqual(zone["state"], "INVALIDATED")

    def test_timeframe_records_are_isolated_by_contract(self):
        m15 = fvg({"time": 0, "high": 10, "low": 9}, {"time": 900}, {"time": 1800, "low": 10.01, "high": 11}, 900)
        h1_bad_cadence = fvg({"time": 0, "high": 10, "low": 9}, {"time": 900}, {"time": 1800, "low": 10.01, "high": 11}, 3600)
        self.assertIsNotNone(m15)
        self.assertIsNone(h1_bad_cadence)

    def test_tick_size_025_fixture(self):
        zone = fvg({"time": 0, "high": 10, "low": 9}, {"time": 60},
                   {"time": 120, "low": 10.25, "high": 11}, 60, tick=0.25)
        self.assertEqual(zone["ce"], 10.125)


if __name__ == "__main__":
    unittest.main()
