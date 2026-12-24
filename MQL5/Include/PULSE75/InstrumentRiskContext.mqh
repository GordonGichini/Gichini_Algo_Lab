#ifndef PULSE75_INSTRUMENT_RISK_CONTEXT_MQH
#define PULSE75_INSTRUMENT_RISK_CONTEXT_MQH
#include "RiskCalculator.mqh"

bool P75LoadInstrumentRiskSpec(const string symbol,P75InstrumentRiskSpec &s)
  {
   s.symbol=symbol;
   long value=0;
   if(!SymbolInfoInteger(symbol,SYMBOL_DIGITS,value)) return false;
   s.digits=(int)value;
   if(!SymbolInfoInteger(symbol,SYMBOL_TRADE_CALC_MODE,s.calculation_mode)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE,s.tick_size)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE,s.tick_value)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE_PROFIT,s.tick_value_profit)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_VALUE_LOSS,s.tick_value_loss)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_TRADE_CONTRACT_SIZE,s.contract_size)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN,s.volume_min)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX,s.volume_max)) return false;
   if(!SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP,s.volume_step)) return false;
   if(!SymbolInfoString(symbol,SYMBOL_CURRENCY_PROFIT,s.profit_currency)) return false;
   if(!SymbolInfoString(symbol,SYMBOL_CURRENCY_MARGIN,s.margin_currency)) return false;
   s.account_currency=AccountInfoString(ACCOUNT_CURRENCY);
   if(s.account_currency=="") return false;
   return (s.tick_size>0 && s.volume_min>0 && s.volume_step>0 && s.volume_max>=s.volume_min);
  }

// Estimates at explicit hypothetical prices only. No order request is created.
P75RiskReason P75CalculateInstrumentRisk(const P75RiskRequest &q,
                                         P75InstrumentRiskSpec &s,
                                         P75RiskResult &out)
  {
   P75RiskReason request_reason=P75ValidateRiskRequest(q,s,-1.0,1.0);
   if(request_reason!=P75_RISK_OK)
     { ZeroMemory(out); out.reason_code=request_reason; return request_reason; }
   double sign=(q.direction==P75_RISK_BUY ? 1.0 : -1.0);
   double entry=q.entry+sign*q.entry_buffer;
   double stop=q.stop_loss-sign*q.exit_buffer;
   double target=q.take_profit-sign*q.exit_buffer;
   ENUM_ORDER_TYPE type=(q.direction==P75_RISK_BUY ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   double one_stop=0.0,one_target=0.0;
   ResetLastError();
   if(!OrderCalcProfit(type,s.symbol,1.0,entry,stop,one_stop))
     { ZeroMemory(out); out.reason_code=P75_RISK_PROFIT_CALCULATION_FAILED; return out.reason_code; }
   ResetLastError();
   if(!OrderCalcProfit(type,s.symbol,1.0,entry,target,one_target))
     { ZeroMemory(out); out.reason_code=P75_RISK_PROFIT_CALCULATION_FAILED; return out.reason_code; }
   P75RiskReason reason=P75CalculateRisk(q,s,one_stop,one_target,out);
   if(reason!=P75_RISK_OK && reason!=P75_RISK_MIN_VOLUME_EXCEEDS_RISK) return reason;

   double volume=(reason==P75_RISK_MIN_VOLUME_EXCEEDS_RISK ? s.volume_min : out.normalized_volume);
   while(volume>=s.volume_min-1e-10)
     {
      out.normalized_volume=volume;
      double stop_profit=0.0,target_profit=0.0;
      ResetLastError();
      bool stop_ok=OrderCalcProfit(type,s.symbol,volume,out.entry_price,out.stop_loss,stop_profit);
      ResetLastError();
      bool target_ok=OrderCalcProfit(type,s.symbol,volume,out.entry_price,out.take_profit,target_profit);
      if(!stop_ok || !target_ok)
        { out.valid=false; out.gross_estimated_reward=0.0; out.estimated_cost=0.0; out.estimated_loss=0.0; out.actual_risk_percent=0.0; out.estimated_reward=0.0; out.reward_to_risk=0.0; out.reason_code=P75_RISK_PROFIT_CALCULATION_FAILED; return out.reason_code; }
      if(!MathIsValidNumber(stop_profit) || !MathIsValidNumber(target_profit))
        { out.valid=false; out.gross_estimated_reward=0.0; out.estimated_cost=0.0; out.estimated_loss=0.0; out.actual_risk_percent=0.0; out.estimated_reward=0.0; out.reward_to_risk=0.0; out.reason_code=P75_RISK_PROFIT_CALCULATION_FAILED; return out.reason_code; }
      if(stop_profit>=0.0)
        { out.estimated_loss=0.0; out.estimated_cost=q.extra_round_trip_cost_per_lot*volume; out.estimated_reward=target_profit-out.estimated_cost; out.actual_risk_percent=0.0; out.reward_to_risk=0.0; out.valid=false; out.reason_code=P75_RISK_STOP_NOT_LOSS; return out.reason_code; }
      double cost=q.extra_round_trip_cost_per_lot*volume;
      double loss=-stop_profit+cost;
      double gross_reward=target_profit;
      double reward=gross_reward-cost;
      out.estimated_loss=loss; out.gross_estimated_reward=gross_reward;
      out.estimated_cost=cost; out.estimated_reward=reward;
      out.actual_risk_percent=(q.reference_capital>0.0 ? 100.0*loss/q.reference_capital : 0.0);
      out.reward_to_risk=(loss>0.0 && reward>0.0 ? reward/loss : 0.0);
      if(loss<=out.risk_amount+P75RiskMoneyTolerance(out.risk_amount))
        {
         if(reward<=0.0) { out.valid=false; out.reason_code=P75_RISK_NONPOSITIVE_REWARD; return out.reason_code; }
         out.normalized_volume=volume; out.valid=true; out.reason_code=P75_RISK_OK;
         return out.reason_code;
        }
      volume=NormalizeDouble(volume-s.volume_step,8);
     }
   out.valid=false; out.reason_code=P75_RISK_MIN_VOLUME_EXCEEDS_RISK; return out.reason_code;
  }

// Convenience entry point for EA callers: the chosen risk basis is fresh equity.
P75RiskReason P75CalculateEquityRisk(const string symbol,
                                     const P75RiskDirection direction,
                                     const double risk_percent,
                                     const double entry,
                                     const double stop_loss,
                                     const double take_profit,
                                     const double entry_buffer,
                                     const double exit_buffer,
                                     const double extra_round_trip_cost_per_lot,
                                     P75RiskResult &out)
  {
   P75InstrumentRiskSpec spec;
   if(!P75LoadInstrumentRiskSpec(symbol,spec))
     { ZeroMemory(out); out.reason_code=P75_RISK_INVALID_SPECIFICATION; return out.reason_code; }
   P75RiskRequest q;
   q.direction=direction; q.capital_basis=P75_CAPITAL_EQUITY;
   q.reference_capital=AccountInfoDouble(ACCOUNT_EQUITY); q.risk_percent=risk_percent;
   q.entry=entry; q.stop_loss=stop_loss; q.take_profit=take_profit;
   q.entry_buffer=entry_buffer; q.exit_buffer=exit_buffer;
   q.extra_round_trip_cost_per_lot=extra_round_trip_cost_per_lot;
   return P75CalculateInstrumentRisk(q,spec,out);
  }

#endif
