#ifndef PULSE75_RISK_TYPES_MQH
#define PULSE75_RISK_TYPES_MQH

enum P75RiskDirection { P75_RISK_INVALID=0, P75_RISK_BUY=1, P75_RISK_SELL=-1 };
enum P75CapitalBasis { P75_CAPITAL_EQUITY=0, P75_CAPITAL_BALANCE=1 };
enum P75RiskReason
  {
   P75_RISK_OK=0,
   P75_RISK_INVALID_DIRECTION,
   P75_RISK_INVALID_CAPITAL,
   P75_RISK_INVALID_PERCENT,
   P75_RISK_INVALID_PRICE,
   P75_RISK_INVALID_STOP,
   P75_RISK_INVALID_TARGET,
   P75_RISK_INVALID_SPECIFICATION,
   P75_RISK_PROFIT_CALCULATION_FAILED,
   P75_RISK_STOP_NOT_LOSS,
   P75_RISK_TARGET_NOT_PROFIT,
   P75_RISK_MIN_VOLUME_EXCEEDS_RISK,
   P75_RISK_INVALID_VOLUME_GRID,
   P75_RISK_EXCEEDS_BUDGET,
   P75_RISK_NONPOSITIVE_REWARD,
   P75_RISK_CAPACITY_REACHED
  };

struct P75InstrumentRiskSpec
  {
   string symbol;
   int digits;
   long calculation_mode;
   double tick_size;
   double tick_value;
   double tick_value_profit;
   double tick_value_loss;
   double contract_size;
   double volume_min;
   double volume_max;
   double volume_step;
   string profit_currency;
   string margin_currency;
   string account_currency;
  };

struct P75RiskRequest
  {
   P75RiskDirection direction;
   P75CapitalBasis capital_basis;
   double reference_capital;
   double risk_percent;
   double entry;
   double stop_loss;
   double take_profit;
   double entry_buffer;
   double exit_buffer;
   double extra_round_trip_cost_per_lot;
  };

struct P75RiskResult
  {
   bool valid;
   P75RiskReason reason_code;
   string symbol;
   P75RiskDirection direction;
   double reference_capital;
   P75CapitalBasis reference_capital_basis;
   double risk_percent;
   double risk_amount;
   double entry_price;
   double stop_loss;
   double take_profit;
   double one_lot_loss;
   double raw_volume;
   double normalized_volume;
   double gross_estimated_reward;
   double estimated_cost;
   double estimated_loss;
   double actual_risk_percent;
   double estimated_reward;
   double reward_to_risk;
   double tick_size;
   double tick_value;
   double volume_min;
   double volume_max;
   double volume_step;
   bool max_volume_capped;
   datetime calculation_timestamp;
  };

string P75RiskReasonName(const P75RiskReason reason)
  {
   switch(reason)
     {
      case P75_RISK_OK: return "OK";
      case P75_RISK_INVALID_DIRECTION: return "INVALID_DIRECTION";
      case P75_RISK_INVALID_CAPITAL: return "INVALID_CAPITAL";
      case P75_RISK_INVALID_PERCENT: return "INVALID_PERCENT";
      case P75_RISK_INVALID_PRICE: return "INVALID_PRICE";
      case P75_RISK_INVALID_STOP: return "INVALID_STOP";
      case P75_RISK_INVALID_TARGET: return "INVALID_TARGET";
      case P75_RISK_INVALID_SPECIFICATION: return "INVALID_SPECIFICATION";
      case P75_RISK_PROFIT_CALCULATION_FAILED: return "PROFIT_CALCULATION_FAILED";
      case P75_RISK_STOP_NOT_LOSS: return "STOP_NOT_LOSS";
      case P75_RISK_TARGET_NOT_PROFIT: return "TARGET_NOT_PROFIT";
      case P75_RISK_MIN_VOLUME_EXCEEDS_RISK: return "MIN_VOLUME_EXCEEDS_RISK";
      case P75_RISK_INVALID_VOLUME_GRID: return "INVALID_VOLUME_GRID";
      case P75_RISK_EXCEEDS_BUDGET: return "EXCEEDS_BUDGET";
      case P75_RISK_NONPOSITIVE_REWARD: return "NONPOSITIVE_REWARD";
      case P75_RISK_CAPACITY_REACHED: return "CAPACITY_REACHED";
     }
   return "UNKNOWN_REASON";
  }

#endif
