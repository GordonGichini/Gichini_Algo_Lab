"""Independent numeric fixtures for the M3 MQL5 calculator contract.

These tests are a Python arithmetic oracle, not a substitute for compiling or
running the MQL5 self-test against the active terminal.
"""

import math
import unittest


def calculate(capital, risk_percent, min_volume, max_volume, step, stop_pl_1lot, target_pl_1lot, cost_per_lot=0.0):
    if not all(math.isfinite(x) for x in (capital, risk_percent, min_volume, max_volume, step, stop_pl_1lot, target_pl_1lot, cost_per_lot)):
        return {"valid": False, "reason": "invalid_context"}
    if capital <= 0 or risk_percent <= 0 or step <= 0 or min_volume <= 0 or max_volume < min_volume:
        return {"valid": False, "reason": "invalid_context"}
    if stop_pl_1lot >= 0:
        return {"valid": False, "reason": "stop_not_loss"}
    if target_pl_1lot <= 0 or cost_per_lot < 0:
        return {"valid": False, "reason": "invalid_reward_or_cost"}

    budget = capital * risk_percent / 100.0
    one_lot_loss = -stop_pl_1lot + cost_per_lot
    gross_reward_per_lot = target_pl_1lot
    net_reward_per_lot = gross_reward_per_lot - cost_per_lot
    if one_lot_loss <= 0 or net_reward_per_lot <= 0:
        return {"valid": False, "reason": "nonpositive_reward"}
    raw = budget / one_lot_loss
    if raw < min_volume:
        return {"valid": False, "reason": "min_volume_exceeds_risk", "budget": budget}
    max_steps = math.floor((max_volume - min_volume) / step + 1e-9)
    steps = min(math.floor((min(raw, max_volume) - min_volume) / step + 1e-9), max_steps)
    volume = round(min_volume + steps * step, 8)
    loss = one_lot_loss * volume
    gross_reward = gross_reward_per_lot * volume
    cost = cost_per_lot * volume
    net_reward = gross_reward - cost
    return {
        "valid": loss <= budget + max(1e-12, abs(budget) * 1e-12) and net_reward > 0,
        "reason": "ok" if loss <= budget + max(1e-12, abs(budget) * 1e-12) and net_reward > 0 else "invalid",
        "budget": budget,
        "raw_volume": raw,
        "volume": volume,
        "loss": loss,
        "gross_reward": gross_reward,
        "cost": cost,
        "net_reward": net_reward,
        "actual_risk_percent": 100.0 * loss / capital,
        "rr": net_reward / loss,
    }


class RiskReferenceTests(unittest.TestCase):
    def test_simulated_thousand_capital_fixture(self):
        result = calculate(1000.0, 1.0, 0.01, 10.0, 0.01, -2.0, 6.0)
        self.assertTrue(result["valid"])
        self.assertEqual(result["budget"], 10.0)
        self.assertEqual(result["volume"], 5.0)
        self.assertEqual(result["loss"], 10.0)
        self.assertEqual(result["net_reward"], 30.0)
        self.assertEqual(result["rr"], 3.0)

    def test_step_rounding_is_downward_and_recalculates_actual_risk(self):
        result = calculate(1000.0, 1.0, 0.01, 10.0, 0.01, -3.0, 6.0)
        self.assertAlmostEqual(result["raw_volume"], 10.0 / 3.0, places=12)
        self.assertEqual(result["volume"], 3.33)
        self.assertAlmostEqual(result["loss"], 9.99, places=12)
        self.assertAlmostEqual(result["actual_risk_percent"], 0.999, places=12)

    def test_subcent_budget_loss_reward_and_ratio_keep_precision(self):
        result = calculate(0.12, 1.0, 0.01, 15.0, 0.001, -0.02, 0.04)
        self.assertTrue(result["valid"])
        self.assertAlmostEqual(result["budget"], 0.0012, places=15)
        self.assertAlmostEqual(result["loss"], 0.0012, places=15)
        self.assertAlmostEqual(result["net_reward"], 0.0024, places=15)
        self.assertAlmostEqual(result["rr"], 2.0, places=12)
        self.assertEqual(f"{result['net_reward']:.2f}", "0.00")
        self.assertGreater(result["net_reward"], 0.0)

    def test_cost_is_separate_and_nonpositive_net_reward_is_invalid(self):
        result = calculate(1000.0, 1.0, 0.01, 10.0, 0.01, -2.0, 6.0, 7.0)
        self.assertFalse(result["valid"])
        self.assertEqual(result["reason"], "nonpositive_reward")

    def test_minimum_volume_rejection_and_maximum_cap(self):
        rejected = calculate(100.0, 1.0, 0.01, 15.0, 0.001, -200.0, 600.0)
        capped = calculate(100000.0, 1.0, 0.01, 15.0, 0.001, -2.0, 6.0)
        self.assertEqual(rejected["reason"], "min_volume_exceeds_risk")
        self.assertTrue(capped["valid"])
        self.assertEqual(capped["volume"], 15.0)
        self.assertLessEqual(capped["loss"], capped["budget"])

    def test_zero_or_nonfinite_profit_context_is_rejected(self):
        self.assertEqual(calculate(1000, 1, 0.01, 10, 0.01, 0.0, 6.0)["reason"], "stop_not_loss")
        self.assertEqual(calculate(1000, 1, 0.01, 10, 0.01, -2.0, 0.0)["reason"], "invalid_reward_or_cost")
        self.assertEqual(calculate(float("nan"), 1, 0.01, 10, 0.01, -2.0, 6.0)["reason"], "invalid_context")


if __name__ == "__main__":
    unittest.main()
