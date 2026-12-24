#ifndef PULSE75_RISK_CALCULATOR_MQH
#define PULSE75_RISK_CALCULATOR_MQH
#include "RiskTypes.mqh"

double P75RiskMoneyTolerance(const double budget)
  {
   return MathMax(1e-12,MathAbs(budget)*1e-12);
  }

P75RiskReason P75ValidateRiskRequest(const P75RiskRequest &q,
                                     const P75InstrumentRiskSpec &s,
                                     const double one_lot_stop_profit,
                                     const double one_lot_target_profit)
  {
   if(q.direction!=P75_RISK_BUY && q.direction!=P75_RISK_SELL) return P75_RISK_INVALID_DIRECTION;
   if(!MathIsValidNumber(q.reference_capital) || q.reference_capital<=0) return P75_RISK_INVALID_CAPITAL;
   if(!MathIsValidNumber(q.risk_percent) || q.risk_percent<=0 || q.risk_percent>100) return P75_RISK_INVALID_PERCENT;
   if(!MathIsValidNumber(q.entry) || !MathIsValidNumber(q.stop_loss) || !MathIsValidNumber(q.take_profit) || q.entry<=0 || q.stop_loss<=0 || q.take_profit<=0) return P75_RISK_INVALID_PRICE;
   if(!MathIsValidNumber(q.entry_buffer) || !MathIsValidNumber(q.exit_buffer) || !MathIsValidNumber(q.extra_round_trip_cost_per_lot) || q.entry_buffer<0 || q.exit_buffer<0 || q.extra_round_trip_cost_per_lot<0) return P75_RISK_INVALID_PRICE;
   if(q.direction==P75_RISK_BUY && q.stop_loss>=q.entry) return P75_RISK_INVALID_STOP;
   if(q.direction==P75_RISK_BUY && q.take_profit<=q.entry) return P75_RISK_INVALID_TARGET;
   if(q.direction==P75_RISK_SELL && q.stop_loss<=q.entry) return P75_RISK_INVALID_STOP;
   if(q.direction==P75_RISK_SELL && q.take_profit>=q.entry) return P75_RISK_INVALID_TARGET;
   if(s.symbol=="" || s.digits<0 || !MathIsValidNumber(s.tick_size) ||
      !MathIsValidNumber(s.volume_min) || !MathIsValidNumber(s.volume_max) ||
      !MathIsValidNumber(s.volume_step) || s.tick_size<=0 || s.volume_min<=0 ||
      s.volume_max<s.volume_min || s.volume_step<=0) return P75_RISK_INVALID_SPECIFICATION;
   if(!MathIsValidNumber(one_lot_stop_profit) || !MathIsValidNumber(one_lot_target_profit)) return P75_RISK_PROFIT_CALCULATION_FAILED;
   if(one_lot_stop_profit>=0) return P75_RISK_STOP_NOT_LOSS;
   if(one_lot_target_profit<=0) return P75_RISK_TARGET_NOT_PROFIT;
   return P75_RISK_OK;
  }

double P75FloorVolume(const double candidate,const double minimum,const double maximum,const double step)
  {
   if(step<=0 || maximum<minimum || candidate<minimum) return 0.0;
   double max_steps=MathFloor((maximum-minimum)/step+1e-9);
   double steps=MathFloor((candidate-minimum)/step+1e-9);
   if(steps>max_steps) steps=max_steps;
   if(steps<0) return 0.0;
   return NormalizeDouble(minimum+steps*step,8);
  }

P75RiskReason P75CalculateRisk(const P75RiskRequest &q,
                               const P75InstrumentRiskSpec &s,
                               const double one_lot_stop_profit,
                               const double one_lot_target_profit,
                               P75RiskResult &out)
  {
   ZeroMemory(out);
   out.symbol=s.symbol; out.direction=q.direction; out.reference_capital=q.reference_capital;
   out.reference_capital_basis=q.capital_basis; out.risk_percent=q.risk_percent;
   out.tick_size=s.tick_size; out.tick_value=s.tick_value;
   out.volume_min=s.volume_min; out.volume_max=s.volume_max; out.volume_step=s.volume_step;
   out.calculation_timestamp=TimeCurrent();
   P75RiskReason reason=P75ValidateRiskRequest(q,s,one_lot_stop_profit,one_lot_target_profit);
   out.reason_code=reason;
   if(reason!=P75_RISK_OK) return reason;
   double sign=(q.direction==P75_RISK_BUY ? 1.0 : -1.0);
   out.entry_price=q.entry+sign*q.entry_buffer;
   out.stop_loss=q.stop_loss-sign*q.exit_buffer;
   out.take_profit=q.take_profit-sign*q.exit_buffer;
   if(q.direction==P75_RISK_BUY && out.stop_loss>=out.entry_price) { out.reason_code=P75_RISK_INVALID_STOP; return out.reason_code; }
   if(q.direction==P75_RISK_BUY && out.take_profit<=out.entry_price) { out.reason_code=P75_RISK_INVALID_TARGET; return out.reason_code; }
   if(q.direction==P75_RISK_SELL && out.stop_loss<=out.entry_price) { out.reason_code=P75_RISK_INVALID_STOP; return out.reason_code; }
   if(q.direction==P75_RISK_SELL && out.take_profit>=out.entry_price) { out.reason_code=P75_RISK_INVALID_TARGET; return out.reason_code; }
   out.risk_amount=q.reference_capital*q.risk_percent/100.0;
   if(!MathIsValidNumber(out.risk_amount) || out.risk_amount<=0) { out.reason_code=P75_RISK_INVALID_CAPITAL; return out.reason_code; }
   out.one_lot_loss=-one_lot_stop_profit+q.extra_round_trip_cost_per_lot;
   double one_lot_gross_reward=one_lot_target_profit;
   double one_lot_reward=one_lot_gross_reward-q.extra_round_trip_cost_per_lot;
   if(out.one_lot_loss<=0) { out.reason_code=P75_RISK_STOP_NOT_LOSS; return out.reason_code; }
   if(one_lot_reward<=0) { out.reason_code=P75_RISK_NONPOSITIVE_REWARD; return out.reason_code; }
   out.raw_volume=out.risk_amount/out.one_lot_loss;
   if(!MathIsValidNumber(out.raw_volume) || out.raw_volume<=0) { out.reason_code=P75_RISK_INVALID_VOLUME_GRID; return out.reason_code; }
   if(out.raw_volume+1e-10<s.volume_min)
     {
      out.normalized_volume=s.volume_min;
      out.estimated_loss=out.one_lot_loss*s.volume_min;
      out.gross_estimated_reward=one_lot_gross_reward*s.volume_min;
      out.estimated_cost=q.extra_round_trip_cost_per_lot*s.volume_min;
      out.estimated_reward=out.gross_estimated_reward-out.estimated_cost;
      out.actual_risk_percent=100.0*out.estimated_loss/q.reference_capital;
      out.reward_to_risk=(out.estimated_loss>0.0 && out.estimated_reward>0.0 ? out.estimated_reward/out.estimated_loss : 0.0);
      out.reason_code=P75_RISK_MIN_VOLUME_EXCEEDS_RISK;
      return out.reason_code;
     }
   out.max_volume_capped=(out.raw_volume>s.volume_max+1e-10);
   out.normalized_volume=P75FloorVolume(MathMin(out.raw_volume,s.volume_max),s.volume_min,s.volume_max,s.volume_step);
   if(out.normalized_volume<s.volume_min) { out.reason_code=P75_RISK_INVALID_VOLUME_GRID; return out.reason_code; }
   // Provisional linear estimate. InstrumentRiskContext rechecks actual volume P/L.
   out.estimated_loss=out.one_lot_loss*out.normalized_volume;
   out.gross_estimated_reward=one_lot_gross_reward*out.normalized_volume;
   out.estimated_cost=q.extra_round_trip_cost_per_lot*out.normalized_volume;
   out.estimated_reward=out.gross_estimated_reward-out.estimated_cost;
   out.actual_risk_percent=100.0*out.estimated_loss/q.reference_capital;
   out.reward_to_risk=out.estimated_reward/out.estimated_loss;
   if(out.estimated_loss>out.risk_amount+P75RiskMoneyTolerance(out.risk_amount)) { out.reason_code=P75_RISK_EXCEEDS_BUDGET; return out.reason_code; }
   out.valid=true; out.reason_code=P75_RISK_OK; return out.reason_code;
  }

P75RiskReason P75CheckSetupCapacity(const int active_setups,const int maximum_setups=3)
  {
   if(maximum_setups<=0 || active_setups<0) return P75_RISK_CAPACITY_REACHED;
   return (active_setups>=maximum_setups ? P75_RISK_CAPACITY_REACHED : P75_RISK_OK);
  }

#endif
