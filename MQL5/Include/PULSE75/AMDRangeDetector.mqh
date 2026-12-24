#ifndef PULSE75_AMD_RANGE_DETECTOR_MQH
#define PULSE75_AMD_RANGE_DETECTOR_MQH

#include "AMDTypes.mqh"

bool P75BuildAMDRange(const string symbol,const ENUM_TIMEFRAMES timeframe,
                      P75Swing &swings[],const int swing_count,
                      const double tick_size,P75AMDRange &range,
                      P75AMDReason &reason)
  {
   reason=P75_AMD_REASON_INSUFFICIENT_HISTORY;
   if(symbol=="" || PeriodSeconds(timeframe)<=0 || tick_size<=0.0 ||
      !MathIsValidNumber(tick_size) || swing_count<4 || ArraySize(swings)<swing_count)
      return false;

   int first=swing_count-4;
   int high_count=0,low_count=0;
   double high_a=0.0,high_b=0.0,low_a=0.0,low_b=0.0;
   string high_id_a="",high_id_b="",low_id_a="",low_id_b="";
   datetime previous_confirmation=0;
   datetime previous_pivot=0;
   datetime range_start=0;
   datetime fourth_confirmation=0;
   for(int i=first;i<swing_count;i++)
     {
      P75Swing swing=swings[i];
      if(!swing.valid || swing.symbol!=symbol || swing.timeframe!=timeframe ||
         swing.id=="" || swing.price<=0.0 || swing.pivot_timestamp<=0 ||
         swing.confirmation_candle_timestamp<=swing.pivot_timestamp ||
         swing.pivot_timestamp<=previous_pivot ||
         swing.confirmation_candle_timestamp<=previous_confirmation ||
         !MathIsValidNumber(swing.price))
        { reason=P75_AMD_REASON_INSUFFICIENT_HISTORY; return false; }
      if(i>first && swing.direction==swings[i-1].direction)
        { reason=P75_AMD_REASON_INSUFFICIENT_HISTORY; return false; }
      previous_confirmation=swing.confirmation_candle_timestamp;
      previous_pivot=swing.pivot_timestamp;
      if(range_start==0 || swing.pivot_timestamp<range_start) range_start=swing.pivot_timestamp;
      fourth_confirmation=swing.confirmation_candle_timestamp;
      if(swing.direction==P75_SWING_HIGH)
        {
         high_count++;
         if(high_count==1) { high_a=swing.price; high_id_a=swing.id; }
         else { high_b=swing.price; high_id_b=swing.id; }
        }
      else if(swing.direction==P75_SWING_LOW)
        {
         low_count++;
         if(low_count==1) { low_a=swing.price; low_id_a=swing.id; }
         else { low_b=swing.price; low_id_b=swing.id; }
        }
      else
        { reason=P75_AMD_REASON_INSUFFICIENT_HISTORY; return false; }
     }
   if(high_count!=2 || low_count!=2)
      return false;

   range.symbol=symbol; range.timeframe=timeframe;
   range.high=MathMax(high_a,high_b); range.low=MathMin(low_a,low_b);
   range.start_timestamp=range_start;
   range.fourth_swing_confirmation_timestamp=fourth_confirmation;
   range.duration_bars=0;
   range.swing_high_1_id=high_id_a; range.swing_high_2_id=high_id_b;
   range.swing_low_1_id=low_id_a; range.swing_low_2_id=low_id_b;
   if(range.high-range.low<=tick_size*0.5)
      { reason=P75_AMD_REASON_RANGE_NOT_CONTAINED; return false; }
   reason=P75_AMD_REASON_RANGE_SWINGS_READY;
   return true;
  }

bool P75AMDRangeContained(P75Candle &candles[],const int count,
                          const datetime through,const P75AMDRange &range,
                          const double tolerance,int &duration_bars,
                          P75AMDReason &reason)
  {
   duration_bars=0;
   reason=P75_AMD_REASON_INSUFFICIENT_HISTORY;
   if(count<1 || count>ArraySize(candles) || through<range.start_timestamp ||
      !MathIsValidNumber(tolerance) || tolerance<0.0)
      return false;
   int period_seconds=PeriodSeconds(range.timeframe);
   if(period_seconds<=0) return false;
   int start=-1,last=-1;
   for(int i=0;i<count;i++)
     {
      if(candles[i].symbol!=range.symbol || candles[i].timeframe!=range.timeframe ||
         !candles[i].valid)
        { reason=P75_AMD_REASON_INVALID_CANDLE; return false; }
      if(candles[i].timestamp==range.start_timestamp) start=i;
      if(candles[i].timestamp==through) last=i;
     }
   if(start<0 || last<start)
      { reason=P75_AMD_REASON_INSUFFICIENT_HISTORY; return false; }
   for(int i=start;i<=last;i++)
     {
      if(i>start && (candles[i].timestamp-candles[i-1].timestamp)!=period_seconds)
        { reason=P75_AMD_REASON_DATA_GAP; return false; }
      if(candles[i].close<range.low-tolerance || candles[i].close>range.high+tolerance)
        { reason=P75_AMD_REASON_RANGE_NOT_CONTAINED; return false; }
     }
   duration_bars=last-start+1;
   reason=P75_AMD_REASON_RANGE_CONFIRMED;
   return true;
  }

bool P75ComputeAMDATR14(P75Candle &candles[],const int count,const datetime through,
                        double &atr)
  {
   atr=0.0;
   if(count<15 || count>ArraySize(candles)) return false;
   int last=-1;
   for(int i=1;i<count;i++)
      if(candles[i].timestamp==through) { last=i; break; }
   if(last<14) return false;
   int period_seconds=PeriodSeconds(candles[0].timeframe);
   if(period_seconds<=0) return false;
   for(int i=0;i<=last;i++)
     {
      if(!candles[i].valid || candles[i].symbol!=candles[0].symbol ||
         candles[i].timeframe!=candles[0].timeframe ||
         (i>0 && candles[i].timestamp-candles[i-1].timestamp!=period_seconds))
         return false;
     }

   double sum=0.0;
   for(int i=1;i<=14;i++)
     {
      double previous_close=candles[i-1].close;
      double tr=MathMax(candles[i].high-candles[i].low,
                        MathMax(MathAbs(candles[i].high-previous_close),
                                MathAbs(candles[i].low-previous_close)));
      if(!MathIsValidNumber(tr) || tr<0.0) return false;
      sum+=tr;
     }
   atr=sum/14.0;
   for(int j=15;j<=last;j++)
     {
      double previous_close=candles[j-1].close;
      double tr=MathMax(candles[j].high-candles[j].low,
                        MathMax(MathAbs(candles[j].high-previous_close),
                                MathAbs(candles[j].low-previous_close)));
      if(!MathIsValidNumber(tr) || tr<0.0) return false;
      atr=(atr*13.0+tr)/14.0;
     }
   return (atr>0.0 && MathIsValidNumber(atr));
  }

#endif
