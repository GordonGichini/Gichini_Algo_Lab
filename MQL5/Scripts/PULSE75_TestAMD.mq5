#property strict
#property script_show_inputs
#property description "Deterministic PULSE75 M5 AMD price-pattern state-machine checks"

#include "..\Include\PULSE75\AMDEngine.mqh"

int g_checks=0;
int g_failures=0;
datetime g_base=(datetime)1000000;

void Check(const string label,const bool passed)
  {
   g_checks++;
   if(passed) Print("PASS: ",label);
   else { g_failures++; Print("FAIL: ",label); }
  }

void MakeCandle(const string symbol,const ENUM_TIMEFRAMES timeframe,
                const datetime timestamp,const double high,const double low,
                const double close,P75Candle &candle)
  {
   candle.symbol=symbol; candle.timeframe=timeframe; candle.timestamp=timestamp;
   candle.open=close; candle.high=high; candle.low=low; candle.close=close;
   candle.tick_volume=1; candle.spread=0; candle.real_volume=0; candle.valid=true;
  }

void MakeSwingEvent(const string symbol,const ENUM_TIMEFRAMES timeframe,
                    const P75SwingDirection direction,const double price,
                    const int pivot_bar,const int confirmation_bar,
                    const string id,P75StructureEvent &event)
  {
   ZeroMemory(event);
   event.event_type=P75_EVENT_SWING_CONFIRMED;
   event.reason_code=P75_STRUCTURE_REASON_CONFIRMED_2X2_PIVOT;
   event.symbol=symbol; event.timeframe=timeframe; event.swing_id=id;
   event.direction=direction; event.break_price=price;
   event.pivot_timestamp=g_base+pivot_bar*PeriodSeconds(timeframe);
   event.swing_confirmation_timestamp=g_base+confirmation_bar*PeriodSeconds(timeframe);
   event.confirmation_timestamp=event.swing_confirmation_timestamp;
   event.event_id="SWING|"+id;
   event.swing_class=P75_SWING_UNCLASSIFIED;
  }

void MakeBOS(const string symbol,const ENUM_TIMEFRAMES timeframe,
             const P75StructureEventType type,const int bar,
             P75StructureEvent &events[])
  {
   ArrayResize(events,1);
   P75StructureEvent event;
   ZeroMemory(event);
   event.event_type=type; event.symbol=symbol; event.timeframe=timeframe;
   event.swing_id=StringFormat("%s|%s|bos-ref",symbol,EnumToString(timeframe));
   event.event_id=StringFormat("BOS|%s|%d",EnumToString(timeframe),bar);
   event.confirmation_timestamp=g_base+bar*PeriodSeconds(timeframe);
   event.break_candle_timestamp=event.confirmation_timestamp;
   event.reason_code=P75_STRUCTURE_REASON_CLOSE_CROSSED_REFERENCE;
   events[0]=event;
  }

bool FeedBar(CAMDStateMachine &machine,const string symbol,
             const ENUM_TIMEFRAMES timeframe,const int bar,
             const double high,const double low,const double close,
             P75StructureEvent &structure_events[],P75AMDEvent &amd_events[],
             const P75StructureBias bias=P75_BIAS_UNKNOWN,
             const bool transition_pending=false)
  {
   P75Candle candle;
   datetime timestamp=g_base+bar*PeriodSeconds(timeframe);
   MakeCandle(symbol,timeframe,timestamp,high,low,close,candle);
   P75StructureSnapshot snapshot;
   ZeroMemory(snapshot);
   snapshot.symbol=symbol; snapshot.timeframe=timeframe;
   snapshot.last_closed_timestamp=timestamp;
   snapshot.bias=bias; snapshot.transition_pending=transition_pending;
   return machine.Feed(candle,snapshot,structure_events,ArraySize(structure_events),amd_events);
  }

void AddRangeSwing(P75StructureEvent &events[],const string symbol,
                   const ENUM_TIMEFRAMES timeframe,const P75SwingDirection direction,
                   const double price,const int pivot_bar,const int confirm_bar)
  {
   int size=ArraySize(events);
   ArrayResize(events,size+1);
   MakeSwingEvent(symbol,timeframe,direction,price,pivot_bar,confirm_bar,
                  StringFormat("%s|%s|%d",symbol,EnumToString(timeframe),pivot_bar),events[size]);
  }

void FeedRange(CAMDStateMachine &machine,const string symbol,
               const ENUM_TIMEFRAMES timeframe,const bool bearish_range,
               P75AMDEvent &amd_events[])
  {
   P75StructureEvent structures[];
   for(int bar=0;bar<=9;bar++)
     {
      ArrayResize(structures,0);
      if(bar==4) AddRangeSwing(structures,symbol,timeframe,P75_SWING_LOW,90,2,4);
      if(bar==5) AddRangeSwing(structures,symbol,timeframe,P75_SWING_HIGH,110,3,5);
      if(bar==8) AddRangeSwing(structures,symbol,timeframe,P75_SWING_LOW,(bearish_range ? 92 : 95),6,8);
      if(bar==9) AddRangeSwing(structures,symbol,timeframe,P75_SWING_HIGH,(bearish_range ? 108 : 105),7,9);
      FeedBar(machine,symbol,timeframe,bar,106,94,100,structures,amd_events);
     }
  }

void OnStart()
  {
   const string symbol="AMD_TEST";
   const ENUM_TIMEFRAMES timeframe=PERIOD_H4;
   const double tick=1.0;
   P75AMDEvent amd_events[];
   P75StructureEvent structures[];

   P75Swing insufficient_swings[];
   ArrayResize(insufficient_swings,3);
   P75AMDRange rejected_range;
   P75AMDReason rejected_reason;
   Check("fewer than four M4 swings cannot form an accumulation range",
         !P75BuildAMDRange(symbol,timeframe,insufficient_swings,
                           ArraySize(insufficient_swings),tick,rejected_range,rejected_reason));

   CAMDStateMachine bull;
   Check("bullish stream initializes",bull.InitializeStream(symbol,timeframe,tick));
   FeedRange(bull,symbol,timeframe,false,amd_events);
   P75AMDSequence sequence;
   Check("range requires four alternating confirmed swings",
         bull.Snapshot(sequence) && sequence.state==P75_AMD_ACCUMULATION &&
         sequence.range_high==110 && sequence.range_low==90 && sequence.range_duration_bars==8);
   Check("range timestamp is the fourth pivot confirmation candle",
         sequence.range_confirmation_timestamp==g_base+9*14400);
   Check("range startup records four M4 swing IDs",
         sequence.swing_high_1_id!="" && sequence.swing_high_2_id!="" &&
         sequence.swing_low_1_id!="" && sequence.swing_low_2_id!="");
   Check("normalized volatility remains unavailable before ATR warmup",
         !sequence.volatility_available);
   P75Candle atr_candles[];
   ArrayResize(atr_candles,15);
   for(int atr_index=0;atr_index<15;atr_index++)
      MakeCandle(symbol,timeframe,g_base+atr_index*PeriodSeconds(timeframe),101,99,100,
                 atr_candles[atr_index]);
   double atr_value=0.0;
   Check("Wilder ATR(14) computes after a complete warmup",
         P75ComputeAMDATR14(atr_candles,ArraySize(atr_candles),
                            atr_candles[14].timestamp,atr_value) && atr_value>0.0);
   atr_candles[7].timestamp++;
   Check("Wilder ATR is unavailable across a missing H4 interval",
         !P75ComputeAMDATR14(atr_candles,ArraySize(atr_candles),
                             atr_candles[14].timestamp,atr_value));

   ArrayResize(structures,0);
   Check("downside raid and same-bar close reclaim are accepted",
         FeedBar(bull,symbol,timeframe,10,105,89,91,structures,amd_events) &&
         bull.Snapshot(sequence) && sequence.state==P75_AMD_MANIPULATION &&
         sequence.direction==P75_AMD_BULLISH && sequence.sweep_timestamp==g_base+10*14400 &&
         sequence.reclaim_timestamp==sequence.sweep_timestamp);
   MakeBOS(symbol,timeframe,P75_EVENT_BULLISH_BOS,11,structures);
   Check("post-reclaim bullish M4 BOS is retained",
         FeedBar(bull,symbol,timeframe,11,106,94,100,structures,amd_events) &&
         bull.Snapshot(sequence) && sequence.m4_bos_event_id!="");
   ArrayResize(structures,0);
   Check("first bullish expansion close is only a candidate",
         FeedBar(bull,symbol,timeframe,12,112,100,111,structures,amd_events) &&
         bull.Snapshot(sequence) && sequence.state==P75_AMD_DISTRIBUTION_CANDIDATE);
   Check("second bullish close confirms distribution",
         FeedBar(bull,symbol,timeframe,13,113,101,112,structures,amd_events) &&
         bull.Snapshot(sequence) && sequence.state==P75_AMD_DISTRIBUTION &&
         sequence.distribution_confirmation_timestamp==g_base+13*14400);
   Check("duplicate/out-of-order H4 candle is rejected",
         !FeedBar(bull,symbol,timeframe,13,113,101,112,structures,amd_events) &&
         ArraySize(amd_events)==0);

   CAMDStateMachine trending;
   trending.InitializeStream(symbol,timeframe,tick);
   for(int bar=0;bar<=9;bar++)
     {
      ArrayResize(structures,0);
      if(bar==4) AddRangeSwing(structures,symbol,timeframe,P75_SWING_LOW,90,2,4);
      if(bar==5) AddRangeSwing(structures,symbol,timeframe,P75_SWING_HIGH,110,3,5);
      if(bar==8) AddRangeSwing(structures,symbol,timeframe,P75_SWING_LOW,95,6,8);
      if(bar==9) AddRangeSwing(structures,symbol,timeframe,P75_SWING_HIGH,105,7,9);
      FeedBar(trending,symbol,timeframe,bar,106,94,100,structures,amd_events,
              (bar==9 ? P75_BIAS_BULLISH : P75_BIAS_UNKNOWN));
     }
   Check("directional M4 context cannot be mislabeled accumulation",
         trending.Snapshot(sequence) && sequence.state==P75_AMD_UNKNOWN);

   CAMDStateMachine late_pivot;
   late_pivot.InitializeStream(symbol,timeframe,tick);
   for(int bar=0;bar<=9;bar++)
     {
      ArrayResize(structures,0);
      if(bar==4) AddRangeSwing(structures,symbol,timeframe,P75_SWING_LOW,90,2,4);
      if(bar==5) AddRangeSwing(structures,symbol,timeframe,P75_SWING_HIGH,110,3,5);
      if(bar==8) AddRangeSwing(structures,symbol,timeframe,P75_SWING_LOW,95,6,8);
      FeedBar(late_pivot,symbol,timeframe,bar,106,94,100,structures,amd_events);
     }
   Check("range cannot confirm before the fourth swing confirmation bar",
         late_pivot.Snapshot(sequence) && sequence.state==P75_AMD_UNKNOWN);
   ArrayResize(structures,0);
   AddRangeSwing(structures,symbol,timeframe,P75_SWING_HIGH,105,7,10);
   Check("fourth swing becomes usable on its confirmation candle",
         FeedBar(late_pivot,symbol,timeframe,10,106,94,100,structures,amd_events) &&
         late_pivot.Snapshot(sequence) && sequence.state==P75_AMD_ACCUMULATION &&
         sequence.range_confirmation_timestamp==g_base+10*PeriodSeconds(timeframe));

   CAMDStateMachine h1_independent;
   h1_independent.InitializeStream(symbol,PERIOD_H1,tick);
   ArrayResize(structures,0);
   Check("H1 state instance rejects H4 candle input",
         !FeedBar(h1_independent,symbol,PERIOD_H4,0,106,94,100,structures,amd_events));

   CAMDStateMachine bear;
   Check("bearish stream initializes independently",bear.InitializeStream(symbol,timeframe,tick));
   FeedRange(bear,symbol,timeframe,true,amd_events);
   Check("bearish range candidate is independent of bullish instance",
         bear.Snapshot(sequence) && sequence.state==P75_AMD_ACCUMULATION &&
         bull.Snapshot(sequence) && sequence.state==P75_AMD_DISTRIBUTION);
   ArrayResize(structures,0);
   Check("upside raid with close reclaim creates bearish manipulation",
         FeedBar(bear,symbol,timeframe,10,111,95,109,structures,amd_events) &&
         bear.Snapshot(sequence) && sequence.state==P75_AMD_MANIPULATION &&
         sequence.direction==P75_AMD_BEARISH);
   MakeBOS(symbol,timeframe,P75_EVENT_BEARISH_BOS,11,structures);
   FeedBar(bear,symbol,timeframe,11,106,94,100,structures,amd_events);
   ArrayResize(structures,0);
   Check("bearish expansion needs M4 bearish BOS and two closes",
         FeedBar(bear,symbol,timeframe,12,100,88,89,structures,amd_events) &&
         bear.Snapshot(sequence) && sequence.state==P75_AMD_DISTRIBUTION_CANDIDATE &&
         FeedBar(bear,symbol,timeframe,13,99,87,88,structures,amd_events) &&
         bear.Snapshot(sequence) && sequence.state==P75_AMD_DISTRIBUTION);
   Check("completed distribution remains immutable across later data gap",
         FeedBar(bear,symbol,timeframe,15,100,88,90,structures,amd_events) &&
         bear.Snapshot(sequence) && sequence.state==P75_AMD_DISTRIBUTION &&
         ArraySize(amd_events)==0);

   CAMDStateMachine wick_only;
   wick_only.InitializeStream(symbol,timeframe,tick);
   FeedRange(wick_only,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(wick_only,symbol,timeframe,10,105,89,89,structures,amd_events);
   Check("wick-only sweep without reclaim is not manipulation",
         wick_only.Snapshot(sequence) && sequence.state==P75_AMD_SWEEP_CANDIDATE);
   FeedBar(wick_only,symbol,timeframe,11,105,89,90,structures,amd_events);
   Check("failed next-bar reclaim invalidates sweep",
         wick_only.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_SWEEP_NOT_RECLAIMED);

   CAMDStateMachine next_bar_reclaim;
   next_bar_reclaim.InitializeStream(symbol,timeframe,tick);
   FeedRange(next_bar_reclaim,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(next_bar_reclaim,symbol,timeframe,10,105,89,89,structures,amd_events);
   Check("wick-only penetration remains a sweep candidate until close evidence",
         next_bar_reclaim.Snapshot(sequence) && sequence.state==P75_AMD_SWEEP_CANDIDATE);
   Check("next-bar close reclaim confirms manipulation",
         FeedBar(next_bar_reclaim,symbol,timeframe,11,105,94,100,structures,amd_events) &&
         next_bar_reclaim.Snapshot(sequence) && sequence.state==P75_AMD_MANIPULATION &&
         sequence.reclaim_timestamp==g_base+11*14400);

   CAMDStateMachine ambiguous;
   ambiguous.InitializeStream(symbol,timeframe,tick);
   FeedRange(ambiguous,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(ambiguous,symbol,timeframe,10,105,89,89,structures,amd_events);
   FeedBar(ambiguous,symbol,timeframe,11,111,94,100,structures,amd_events);
   Check("opposite boundary sweep during reclaim window is ambiguous",
         ambiguous.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_AMBIGUOUS_DOUBLE_SWEEP);

   CAMDStateMachine plain_break;
   plain_break.InitializeStream(symbol,timeframe,tick);
   FeedRange(plain_break,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(plain_break,symbol,timeframe,10,110.7,100,110.6,structures,amd_events);
   Check("range breakout without prior reclaim is not distribution",
         plain_break.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_BREAKOUT_WITHOUT_MANIPULATION);

   CAMDStateMachine no_bos;
   no_bos.InitializeStream(symbol,timeframe,tick);
   FeedRange(no_bos,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(no_bos,symbol,timeframe,10,105,89,91,structures,amd_events);
   FeedBar(no_bos,symbol,timeframe,11,105,94,100,structures,amd_events);
   FeedBar(no_bos,symbol,timeframe,12,112,100,111,structures,amd_events);
   Check("expansion without aligned M4 BOS is rejected",
         no_bos.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_M4_BOS_MISSING);

   CAMDStateMachine wrong_bos;
   wrong_bos.InitializeStream(symbol,timeframe,tick);
   FeedRange(wrong_bos,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(wrong_bos,symbol,timeframe,10,105,89,91,structures,amd_events);
   MakeBOS(symbol,timeframe,P75_EVENT_BULLISH_BOS,11,structures);
   structures[0].symbol="OTHER_SYMBOL";
   FeedBar(wrong_bos,symbol,timeframe,11,106,94,100,structures,amd_events);
   ArrayResize(structures,0);
   FeedBar(wrong_bos,symbol,timeframe,12,112,100,111,structures,amd_events);
   Check("BOS from another symbol cannot qualify distribution",
         wrong_bos.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_M4_BOS_MISSING);

   CAMDStateMachine future_bos;
   future_bos.InitializeStream(symbol,timeframe,tick);
   FeedRange(future_bos,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(future_bos,symbol,timeframe,10,105,89,91,structures,amd_events);
   MakeBOS(symbol,timeframe,P75_EVENT_BULLISH_BOS,12,structures);
   FeedBar(future_bos,symbol,timeframe,11,106,94,100,structures,amd_events);
   ArrayResize(structures,0);
   FeedBar(future_bos,symbol,timeframe,12,112,100,111,structures,amd_events);
   Check("future-dated BOS cannot qualify an earlier expansion",
         future_bos.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_M4_BOS_MISSING);

   CAMDStateMachine failed_follow;
   failed_follow.InitializeStream(symbol,timeframe,tick);
   FeedRange(failed_follow,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   FeedBar(failed_follow,symbol,timeframe,10,105,89,91,structures,amd_events);
   MakeBOS(symbol,timeframe,P75_EVENT_BULLISH_BOS,11,structures);
   FeedBar(failed_follow,symbol,timeframe,11,106,94,100,structures,amd_events);
   ArrayResize(structures,0);
   FeedBar(failed_follow,symbol,timeframe,12,112,100,111,structures,amd_events);
   FeedBar(failed_follow,symbol,timeframe,13,109,94,109,structures,amd_events);
   Check("failed second distribution close invalidates expansion",
         failed_follow.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_FAILED_FOLLOW_THROUGH);

   CAMDStateMachine expiry;
   expiry.InitializeStream(symbol,timeframe,tick);
   FeedRange(expiry,symbol,timeframe,false,amd_events);
   for(int age=1;age<=8;age++)
      FeedBar(expiry,symbol,timeframe,9+age,106,94,100,structures,amd_events);
   Check("untouched accumulation expires after measured formation duration",
         expiry.Snapshot(sequence) && sequence.state==P75_AMD_EXPIRED && sequence.expiry_bars==8);

   CAMDStateMachine gap;
   gap.InitializeStream(symbol,timeframe,tick);
   FeedRange(gap,symbol,timeframe,false,amd_events);
   ArrayResize(structures,0);
   Check("missing H4 interval invalidates without bridging",
         FeedBar(gap,symbol,timeframe,11,106,94,100,structures,amd_events) &&
         gap.Snapshot(sequence) && sequence.state==P75_AMD_INVALIDATED &&
         sequence.reason_code==P75_AMD_REASON_DATA_GAP);

   // Integration uses the real M2/M4 interfaces when V75 H4 history is ready.
   CMarketDataEngine market_data;
   bool market_ready=market_data.Initialize("Volatility 75 Index");
   CMarketStructureEngine market_structure;
   bool structure_ready=(market_ready && market_structure.Initialize(market_data));
   CAMDEngine integration;
   bool amd_ready=(structure_ready && integration.Initialize(market_data,market_structure));
   Check("M5 startup integrates with synchronized M2/M4 H4 data",amd_ready);
   if(amd_ready && integration.Snapshot(sequence))
      Print("M5_INTEGRATION state=",P75AMDStateName(sequence.state),
            " sequence=",sequence.id," range_low=",sequence.range_low,
            " range_high=",sequence.range_high,
            " range_width_atr=",sequence.range_width_atr,
            " volatility_available=",sequence.volatility_available);

   PrintFormat("PULSE75 M5 self-test finished: checks=%d failures=%d",g_checks,g_failures);
   if(g_failures==0) Print("PULSE75 M5 SELF-TEST PASSED; no signals or orders submitted");
   else Print("PULSE75 M5 SELF-TEST FAILED; no signals or orders submitted");
  }
