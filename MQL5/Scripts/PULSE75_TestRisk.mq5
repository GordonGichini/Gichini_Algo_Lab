#property strict
#property script_show_inputs
#include "..\Include\PULSE75\InstrumentRiskContext.mqh"

int g_checks=0,g_failures=0;
void Check(const string name,const bool passed)
  {
   g_checks++;
   if(!passed) { g_failures++; Print("FAIL: ",name); }
   else Print("PASS: ",name);
  }

void OnStart()
  {
   // Pure fixtures use fixed simulated capital; only the runtime section reads account equity.
   P75InstrumentRiskSpec s;
   s.symbol="TEST"; s.digits=2; s.calculation_mode=0; s.tick_size=0.01;
   s.tick_value=1; s.tick_value_profit=1; s.tick_value_loss=1; s.contract_size=1;
   s.volume_min=0.01; s.volume_max=10.0; s.volume_step=0.01;
   s.profit_currency="USD"; s.margin_currency="USD"; s.account_currency="USD";
   P75RiskRequest q;
   q.direction=P75_RISK_BUY; q.capital_basis=P75_CAPITAL_EQUITY;
   q.reference_capital=1000; q.risk_percent=1; q.entry=100; q.stop_loss=98;
   q.take_profit=106; q.entry_buffer=0; q.exit_buffer=0; q.extra_round_trip_cost_per_lot=0;
   P75RiskResult r;
   Check("BUY calculation",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_OK);
   Check("1 percent budget",MathAbs(r.risk_amount-10)<1e-8);
   Check("raw volume",MathAbs(r.raw_volume-5)<1e-8);
   Check("volume grid",MathAbs(r.normalized_volume-5)<1e-8);
   Check("non-exact volume step floors safely",P75CalculateRisk(q,s,-3,6,r)==P75_RISK_OK && MathAbs(r.raw_volume-(10.0/3.0))<1e-8 && MathAbs(r.normalized_volume-3.33)<1e-8 && r.estimated_loss<=r.risk_amount);
   Check("loss reward ratio fixture restored",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_OK);
   Check("estimated loss",MathAbs(r.estimated_loss-10)<1e-8);
   Check("estimated reward",MathAbs(r.estimated_reward-30)<1e-8);
   Check("reward risk",MathAbs(r.reward_to_risk-3)<1e-8);
   q.reference_capital=0.12; q.entry=100; q.stop_loss=99; q.take_profit=102;
   s.volume_min=0.01; s.volume_max=15; s.volume_step=0.001;
   Check("sub-cent risk calculation",P75CalculateRisk(q,s,-0.02,0.04,r)==P75_RISK_OK);
   Check("sub-cent budget retained",MathAbs(r.risk_amount-0.0012)<1e-12);
   Check("sub-cent estimated loss retained",MathAbs(r.estimated_loss-0.0012)<1e-12);
   Check("sub-cent gross reward retained",MathAbs(r.gross_estimated_reward-0.0024)<1e-12);
   Check("sub-cent explicit cost retained",MathAbs(r.estimated_cost)<1e-12);
   Check("sub-cent reward retained",MathAbs(r.estimated_reward-0.0024)<1e-12);
   Check("sub-cent R:R consistency",MathAbs(r.reward_to_risk-2.0)<1e-12 && MathAbs(r.estimated_reward/r.estimated_loss-r.reward_to_risk)<1e-12);
   Check("sub-cent actual risk after normalization",MathAbs(r.actual_risk_percent-(100.0*r.estimated_loss/q.reference_capital))<1e-12 && r.estimated_loss<=r.risk_amount+P75RiskMoneyTolerance(r.risk_amount));
   Check("display precision does not alter sub-cent value",DoubleToString(r.estimated_loss,2)=="0.00" && MathAbs(r.estimated_loss-0.0012)<1e-12);
   Check("capacity zero",P75CheckSetupCapacity(0)==P75_RISK_OK);
   Check("capacity one",P75CheckSetupCapacity(1)==P75_RISK_OK);
   Check("capacity two",P75CheckSetupCapacity(2)==P75_RISK_OK);
   Check("capacity three",P75CheckSetupCapacity(3)==P75_RISK_CAPACITY_REACHED);
   Check("capacity above maximum",P75CheckSetupCapacity(4)==P75_RISK_CAPACITY_REACHED);
   q.reference_capital=1000; s.volume_min=0.01; s.volume_max=10; s.volume_step=0.01;
   q.direction=P75_RISK_SELL; q.entry=100; q.stop_loss=102; q.take_profit=94;
   Check("SELL calculation",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_OK);
   q.direction=P75_RISK_BUY; q.reference_capital=100; q.entry=100; q.stop_loss=98; q.take_profit=106;
   Check("minimum volume budget rejection",P75CalculateRisk(q,s,-200,600,r)==P75_RISK_MIN_VOLUME_EXCEEDS_RISK);
   q.reference_capital=100000;
   Check("maximum volume capped",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_OK && r.max_volume_capped && r.normalized_volume<=s.volume_max);
   q.direction=P75_RISK_INVALID;
   Check("invalid direction",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_DIRECTION);
   q.direction=P75_RISK_BUY; q.entry=0;
   Check("zero entry rejected",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_PRICE);
   q.entry=100; q.stop_loss=100;
   Check("stop at entry rejected",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_STOP);
   q.stop_loss=98; q.take_profit=99;
   Check("wrong target side rejected",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_TARGET);
   q.take_profit=106; q.reference_capital=-1;
   Check("negative capital rejected",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_CAPITAL);
   q.reference_capital=1000; q.risk_percent=0;
   Check("zero risk percent rejected",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_PERCENT);
   q.risk_percent=1; s.tick_size=0;
   Check("invalid tick size rejected",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_SPECIFICATION);
   s.tick_size=0.01; s.volume_step=0;
   Check("invalid volume step rejected",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_SPECIFICATION);
   s.volume_step=0.01;
   Check("stop must lose",P75CalculateRisk(q,s,0,6,r)==P75_RISK_STOP_NOT_LOSS);
   Check("target must profit",P75CalculateRisk(q,s,-2,0,r)==P75_RISK_TARGET_NOT_PROFIT);
   q.extra_round_trip_cost_per_lot=7;
   Check("cost can invalidate net reward consistently",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_NONPOSITIVE_REWARD && !r.valid && r.estimated_reward==0.0 && r.reward_to_risk==0.0);
   q.extra_round_trip_cost_per_lot=0; q.entry_buffer=7;
   Check("adverse entry buffer ordering",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_INVALID_TARGET);
   q.entry_buffer=0; q.exit_buffer=1;
   Check("adverse exit prices",P75CalculateRisk(q,s,-2,6,r)==P75_RISK_OK && r.stop_loss==97 && r.take_profit==105);

   string symbol="Volatility 75 Index";
   double failed_pl=0.0;
   ResetLastError();
   bool failed_call=OrderCalcProfit(ORDER_TYPE_BUY,"P75_M3_INVALID_SYMBOL",0.01,1.0,2.0,failed_pl);
   int failed_error=GetLastError();
   Check("invalid-symbol OrderCalcProfit failure is surfaced",!failed_call && failed_error!=0);
   Print("OCP_DIAG type=BUY symbol=P75_M3_INVALID_SYMBOL volume=0.01000000 open=1.000000000000 stop=2.000000000000 call=",failed_call," error=",failed_error," raw_pl=",DoubleToString(failed_pl,12));
   if(!SymbolSelect(symbol,true)) { Print("RUNTIME BLOCKED: symbol unavailable: ",symbol," error=",GetLastError()); return; }
   P75InstrumentRiskSpec live;
   if(!P75LoadInstrumentRiskSpec(symbol,live)) { Print("RUNTIME BLOCKED: unable to read symbol/account properties; error=",GetLastError()); return; }
   MqlTick tick;
   if(!SymbolInfoTick(symbol,tick) || tick.ask<=0 || tick.bid<=0) { Print("RUNTIME BLOCKED: no usable quote; error=",GetLastError()); return; }
   Print("RISK RUNTIME SPEC symbol=",symbol," digits=",live.digits," calc_mode=",live.calculation_mode,
         " tick_size=",live.tick_size," tick_value=",live.tick_value," tick_profit=",live.tick_value_profit,
         " tick_loss=",live.tick_value_loss," contract_size=",live.contract_size,
         " volume_min=",live.volume_min," volume_max=",live.volume_max," volume_step=",live.volume_step,
         " profit_currency=",live.profit_currency," margin_currency=",live.margin_currency,
         " account_currency=",live.account_currency);
   // The diagnostic range is derived from the live tick value and minimum volume
   // so the expected movement is at least one cent for display distinguishability.
   // This is a diagnostic target only; it is not a minimum risk policy.
   double diagnostic_tick_value=live.tick_value*live.volume_min;
   long diagnostic_ticks=10;
   if(diagnostic_tick_value>0.0)
      diagnostic_ticks=(long)MathMax(10.0,MathCeil(0.01/diagnostic_tick_value));
   double distance=diagnostic_ticks*live.tick_size;
   double p_buy_stop=0,p_buy_target=0,p_sell_stop=0,p_sell_target=0;
   ResetLastError(); bool ok1=OrderCalcProfit(ORDER_TYPE_BUY,symbol,live.volume_min,tick.ask,tick.ask-distance,p_buy_stop); int err1=GetLastError();
   Print("OCP_DIAG type=BUY symbol=",symbol," volume=",DoubleToString(live.volume_min,8)," open=",DoubleToString(tick.ask,live.digits)," stop=",DoubleToString(tick.ask-distance,live.digits)," target=",DoubleToString(tick.ask+distance,live.digits)," stop_call=",ok1," error=",err1," raw_stop_pl=",DoubleToString(p_buy_stop,12));
   ResetLastError(); bool ok2=OrderCalcProfit(ORDER_TYPE_BUY,symbol,live.volume_min,tick.ask,tick.ask+distance,p_buy_target); int err2=GetLastError();
   Print("OCP_DIAG type=BUY symbol=",symbol," volume=",DoubleToString(live.volume_min,8)," open=",DoubleToString(tick.ask,live.digits)," target=",DoubleToString(tick.ask+distance,live.digits)," target_call=",ok2," error=",err2," raw_target_pl=",DoubleToString(p_buy_target,12));
   ResetLastError(); bool ok3=OrderCalcProfit(ORDER_TYPE_SELL,symbol,live.volume_min,tick.bid,tick.bid+distance,p_sell_stop); int err3=GetLastError();
   Print("OCP_DIAG type=SELL symbol=",symbol," volume=",DoubleToString(live.volume_min,8)," open=",DoubleToString(tick.bid,live.digits)," stop=",DoubleToString(tick.bid+distance,live.digits)," target=",DoubleToString(tick.bid-distance,live.digits)," stop_call=",ok3," error=",err3," raw_stop_pl=",DoubleToString(p_sell_stop,12));
   ResetLastError(); bool ok4=OrderCalcProfit(ORDER_TYPE_SELL,symbol,live.volume_min,tick.bid,tick.bid-distance,p_sell_target); int err4=GetLastError();
   Print("OCP_DIAG type=SELL symbol=",symbol," volume=",DoubleToString(live.volume_min,8)," open=",DoubleToString(tick.bid,live.digits)," target=",DoubleToString(tick.bid-distance,live.digits)," target_call=",ok4," error=",err4," raw_target_pl=",DoubleToString(p_sell_target,12));
   Print("OCP_PAIR type=BUY symbol=",symbol," volume=",DoubleToString(live.volume_min,8)," open=",DoubleToString(tick.ask,live.digits)," stop=",DoubleToString(tick.ask-distance,live.digits)," target=",DoubleToString(tick.ask+distance,live.digits)," stop_call=",ok1," stop_error=",err1," raw_stop_pl=",DoubleToString(p_buy_stop,12)," target_call=",ok2," target_error=",err2," raw_target_pl=",DoubleToString(p_buy_target,12));
   Print("OCP_PAIR type=SELL symbol=",symbol," volume=",DoubleToString(live.volume_min,8)," open=",DoubleToString(tick.bid,live.digits)," stop=",DoubleToString(tick.bid+distance,live.digits)," target=",DoubleToString(tick.bid-distance,live.digits)," stop_call=",ok3," stop_error=",err3," raw_stop_pl=",DoubleToString(p_sell_stop,12)," target_call=",ok4," target_error=",err4," raw_target_pl=",DoubleToString(p_sell_target,12));
   Check("live BUY stop/target signs",ok1 && ok2 && p_buy_stop<0 && p_buy_target>0);
   Check("live SELL stop/target signs",ok3 && ok4 && p_sell_stop<0 && p_sell_target>0);
   Print("RISK RUNTIME P/L currency=",live.account_currency," min_volume=",live.volume_min,
         " BUY_stop=",DoubleToString(p_buy_stop,12)," BUY_target=",DoubleToString(p_buy_target,12),
         " SELL_stop=",DoubleToString(p_sell_stop,12)," SELL_target=",DoubleToString(p_sell_target,12));
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double risk_budget=equity*0.01;
   long sizing_ticks=1;
   if(diagnostic_tick_value>0.0 && risk_budget>0.0)
      sizing_ticks=(long)MathMax(1.0,MathFloor((risk_budget*0.5)/diagnostic_tick_value));
   double sizing_distance=sizing_ticks*live.tick_size;
   Print("LIVE_CAPITAL equity=",DoubleToString(equity,12)," risk_percent=1.000000000000 budget=",DoubleToString(risk_budget,12)," diagnostic_sizing_ticks=",sizing_ticks," tick_size=",DoubleToString(live.tick_size,12));
   P75RiskRequest live_q;
   live_q.direction=P75_RISK_BUY; live_q.capital_basis=P75_CAPITAL_EQUITY; live_q.reference_capital=equity;
   live_q.risk_percent=1; live_q.entry=tick.ask; live_q.stop_loss=tick.ask-sizing_distance;
   live_q.take_profit=tick.ask+sizing_distance*2; live_q.entry_buffer=0; live_q.exit_buffer=0;
   live_q.extra_round_trip_cost_per_lot=0;
   P75RiskResult live_result;
   P75RiskReason live_reason=P75CalculateInstrumentRisk(live_q,live,live_result);
   double volume_steps=(live_result.normalized_volume-live.volume_min)/live.volume_step;
   bool grid_valid=MathAbs(volume_steps-MathRound(volume_steps))<1e-8;
   bool valid_sizing=(live_reason==P75_RISK_OK && live_result.valid && grid_valid && live_result.estimated_loss<=live_result.risk_amount+P75RiskMoneyTolerance(live_result.risk_amount) && MathAbs(live_result.actual_risk_percent-100.0*live_result.estimated_loss/equity)<1e-10 && live_result.estimated_reward>0.0 && MathAbs(live_result.reward_to_risk-live_result.estimated_reward/live_result.estimated_loss)<1e-10 && MathAbs(live_result.estimated_reward-(live_result.gross_estimated_reward-live_result.estimated_cost))<1e-12);
   bool safe_minimum_rejection=(live_reason==P75_RISK_MIN_VOLUME_EXCEEDS_RISK && !live_result.valid && live_result.estimated_loss>live_result.risk_amount);
   Check("live BUY sizing valid or safely rejected at minimum",valid_sizing || safe_minimum_rejection);
   Print("RISK RUNTIME RESULT valid=",live_result.valid," reason=",P75RiskReasonName(live_result.reason_code),
         " equity=",DoubleToString(equity,12)," risk_budget=",DoubleToString(live_result.risk_amount,12),
         " one_lot_loss=",DoubleToString(live_result.one_lot_loss,12)," raw_volume=",DoubleToString(live_result.raw_volume,12),
         " volume=",DoubleToString(live_result.normalized_volume,8),
         " estimated_loss=",DoubleToString(live_result.estimated_loss,12)," gross_reward=",DoubleToString(live_result.gross_estimated_reward,12),
         " costs=",DoubleToString(live_result.estimated_cost,12)," net_reward=",DoubleToString(live_result.estimated_reward,12),
         " actual_risk_percent=",DoubleToString(live_result.actual_risk_percent,12)," rr=",DoubleToString(live_result.reward_to_risk,12));
   Print("PULSE75 RISK SELF TEST: ",g_checks," checks, ",g_failures," failures. No orders submitted.");
  }
