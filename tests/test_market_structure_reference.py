"""Independent behavioral oracle for M4's documented market-structure rules."""

import unittest


def pivot(window, tolerance):
    if len(window) != 5:
        raise ValueError("a 2x2 pivot requires five closed bars")
    center = window[2]
    is_high = all(center["high"] - bar["high"] > tolerance for i, bar in enumerate(window) if i != 2)
    is_low = all(bar["low"] - center["low"] > tolerance for i, bar in enumerate(window) if i != 2)
    if is_high and is_low:
        return "ambiguous"
    if is_high:
        return "high"
    if is_low:
        return "low"
    return None


def classify(direction, price, previous, tolerance):
    if previous is None:
        return "unclassified"
    delta = price - previous
    if abs(delta) <= tolerance:
        return "equal_high" if direction == "high" else "equal_low"
    if direction == "high":
        return "HH" if delta > 0 else "LH"
    return "HL" if delta > 0 else "LL"


def classify_break(bias, direction, protected, broken, close, level, tolerance):
    if broken:
        return None
    if bias == "bullish":
        if direction == "low" and protected and close < level - tolerance:
            return "bearish_choch"
        if direction == "high" and not protected and close > level + tolerance:
            return "bullish_bos"
    if bias == "bearish":
        if direction == "high" and protected and close > level + tolerance:
            return "bullish_choch"
        if direction == "low" and not protected and close < level - tolerance:
            return "bearish_bos"
    return None


def confirmed_swings(highs, lows, tolerance):
    swings = []
    for confirmation_index in range(4, len(highs)):
        window = [
            {"high": highs[index], "low": lows[index]}
            for index in range(confirmation_index - 4, confirmation_index + 1)
        ]
        direction = pivot(window, tolerance)
        if direction not in ("high", "low"):
            continue
        pivot_index = confirmation_index - 2
        price = highs[pivot_index] if direction == "high" else lows[pivot_index]
        previous = next(
            (swing["price"] for swing in reversed(swings) if swing["direction"] == direction),
            None,
        )
        swings.append({
            "direction": direction,
            "price": price,
            "class": classify(direction, price, previous, tolerance),
            "pivot_timestamp": 20_000 + pivot_index * 900,
            "confirmation_timestamp": 20_000 + confirmation_index * 900,
        })
    return swings


class MarketStructureReferenceTests(unittest.TestCase):
    def test_2x2_pivot_needs_two_closed_right_bars(self):
        bars = [
            {"high": 9, "low": 7}, {"high": 10, "low": 8},
            {"high": 15, "low": 9}, {"high": 11, "low": 8},
        ]
        with self.assertRaises(ValueError):
            pivot(bars, 0.01)
        self.assertEqual(pivot(bars + [{"high": 10, "low": 7}], 0.01), "high")

    def test_equal_and_dual_pivots_are_explicit(self):
        tied = [
            {"high": 9, "low": 7}, {"high": 10, "low": 8},
            {"high": 15, "low": 9}, {"high": 11, "low": 8},
            {"high": 15, "low": 7},
        ]
        self.assertIsNone(pivot(tied, 0.01))
        outside = [{"high": 10, "low": 5} for _ in range(5)]
        outside[2] = {"high": 12, "low": 3}
        self.assertEqual(pivot(outside, 0.01), "ambiguous")

    def test_swing_progression_and_first_swing(self):
        self.assertEqual(classify("high", 100, None, 0.01), "unclassified")
        self.assertEqual(classify("high", 105, 100, 0.01), "HH")
        self.assertEqual(classify("low", 95, 90, 0.01), "HL")
        self.assertEqual(classify("high", 95, 100, 0.01), "LH")
        self.assertEqual(classify("low", 85, 90, 0.01), "LL")
        self.assertEqual(classify("high", 100.005, 100, 0.01), "equal_high")

    def test_bias_requires_a_complete_matching_pair(self):
        def bias(high_class, low_class):
            if high_class == "HH" and low_class == "HL":
                return "bullish"
            if high_class == "LH" and low_class == "LL":
                return "bearish"
            return "unknown"

        self.assertEqual(bias("HH", "HL"), "bullish")
        self.assertEqual(bias("LH", "LL"), "bearish")
        self.assertEqual(bias("HH", "LL"), "unknown")
        self.assertEqual(bias("equal_high", "HL"), "unknown")

    def test_close_based_bos_choch_and_wick_only_cross(self):
        self.assertEqual(classify_break("bullish", "high", False, False, 101, 100, 0.01), "bullish_bos")
        self.assertEqual(classify_break("bearish", "low", False, False, 99, 100, 0.01), "bearish_bos")
        self.assertEqual(classify_break("bullish", "low", True, False, 99, 100, 0.01), "bearish_choch")
        self.assertEqual(classify_break("bearish", "high", True, False, 101, 100, 0.01), "bullish_choch")
        self.assertIsNone(classify_break("bullish", "high", False, False, 100, 100, 0.01))

    def test_unknown_and_already_broken_references_do_not_emit(self):
        self.assertIsNone(classify_break("unknown", "high", False, False, 110, 100, 0.01))
        self.assertIsNone(classify_break("bullish", "high", False, True, 110, 100, 0.01))

    def test_state_machine_fixtures_confirm_both_structure_pairs(self):
        bull_highs = [96, 97, 96, 97, 98, 100, 98, 98, 97, 98, 99, 110, 101, 100]
        original_bull_lows = [92, 91, 90, 92, 93, 94, 93, 96, 95, 96, 97, 98, 97, 96]
        self.assertNotIn("HL", [swing["class"] for swing in confirmed_swings(bull_highs, original_bull_lows, 0.005)])
        bull_lows = [92, 91, 90, 92, 93, 94, 96, 96, 95, 96, 97, 98, 97, 96]
        bull = confirmed_swings(bull_highs, bull_lows, 0.005)
        self.assertEqual(
            [(s["direction"], s["class"], s["pivot_timestamp"], s["confirmation_timestamp"]) for s in bull],
            [
                ("low", "unclassified", 21_800, 23_600),
                ("high", "unclassified", 24_500, 26_300),
                ("low", "HL", 27_200, 29_000),
                ("high", "HH", 29_900, 31_700),
            ],
        )
        bull_bias = "bullish" if bull[-1]["class"] == "HH" and bull[-2]["class"] == "HL" else "unknown"
        self.assertEqual(bull_bias, "bullish")
        self.assertEqual(bull[-2]["pivot_timestamp"], 27_200)  # protected HL
        self.assertEqual(classify_break(bull_bias, "high", False, False, 111, bull[-1]["price"], 0.005), "bullish_bos")
        self.assertEqual(classify_break(bull_bias, "low", True, False, 94, bull[-2]["price"], 0.005), "bearish_choch")

        original_bear_highs = [108, 109, 110, 108, 107, 106, 107, 104, 105, 104, 103, 102, 103, 104]
        bear_lows = [104, 103, 104, 103, 102, 100, 102, 102, 103, 102, 101, 90, 99, 100]
        self.assertNotIn("LH", [swing["class"] for swing in confirmed_swings(original_bear_highs, bear_lows, 0.005)])
        bear_highs = [108, 109, 110, 108, 107, 106, 104, 104, 105, 104, 103, 102, 103, 104]
        bear = confirmed_swings(bear_highs, bear_lows, 0.005)
        self.assertEqual(
            [(s["direction"], s["class"], s["pivot_timestamp"], s["confirmation_timestamp"]) for s in bear],
            [
                ("high", "unclassified", 21_800, 23_600),
                ("low", "unclassified", 24_500, 26_300),
                ("high", "LH", 27_200, 29_000),
                ("low", "LL", 29_900, 31_700),
            ],
        )
        bear_bias = "bearish" if bear[-1]["class"] == "LL" and bear[-2]["class"] == "LH" else "unknown"
        self.assertEqual(bear_bias, "bearish")
        self.assertEqual(bear[-2]["pivot_timestamp"], 27_200)  # protected LH
        self.assertEqual(classify_break(bear_bias, "low", False, False, 89, bear[-1]["price"], 0.005), "bearish_bos")
        self.assertEqual(classify_break(bear_bias, "high", True, False, 106, bear[-2]["price"], 0.005), "bullish_choch")


if __name__ == "__main__":
    unittest.main()
