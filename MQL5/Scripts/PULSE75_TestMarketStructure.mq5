#property strict
#property script_show_inputs
#property description "Deterministic and M2 integration checks for PULSE75 market structure"

#include "..\Include\PULSE75\MarketStructure.mqh"

int g_checks=0;
int g_failures=0;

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

void OnStart()
  {
   // Strict 2-left/2-right swing-high fixture; pivot is unavailable for four bars.
   CSwingDetector high_detector;
   P75Swing candidate;
   P75Candle c;
   P75PivotStatus result=P75_PIVOT_NONE;
   double highs[5]={9,10,15,11,10};
   double lows[5]={7,8,9,8,7};
   for(int i=0;i<4;i++)
     {
      MakeCandle("TEST",PERIOD_M15,(datetime)(100+i*60),highs[i],lows[i],9,c);
      result=high_detector.AddClosedCandle(c,0.01,candidate);
      Check("pivot not visible before two right bars close",result==P75_PIVOT_NONE);
     }
   MakeCandle("TEST",PERIOD_M15,(datetime)340,highs[4],lows[4],9,c);
   result=high_detector.AddClosedCandle(c,0.01,candidate);
   Check("confirmed swing high detected",result==P75_PIVOT_HIGH);
   Check("swing high pivot timestamp is center candle",candidate.pivot_timestamp==(datetime)220);
   Check("swing high confirmation timestamp is second right candle",candidate.confirmation_candle_timestamp==(datetime)340);
   Check("swing high stores 2x2 strength",candidate.left_strength==2 && candidate.right_strength==2);

   CSwingDetector low_detector;
   double low_lows[5]={8,7,3,6,7};
   for(int j=0;j<4;j++)
     { MakeCandle("TEST",PERIOD_M15,(datetime)(500+j*60),10,low_lows[j],8,c); low_detector.AddClosedCandle(c,0.01,candidate); }
   MakeCandle("TEST",PERIOD_M15,(datetime)740,10,low_lows[4],8,c);
   Check("confirmed swing low detected",low_detector.AddClosedCandle(c,0.01,candidate)==P75_PIVOT_LOW && candidate.price==3);

   P75Candle window[];
   ArrayResize(window,5);
   for(int k=0;k<5;k++) MakeCandle("TEST",PERIOD_M15,(datetime)(1000+k*60),highs[k],lows[k],9,window[k]);
   bool has_high=false,has_low=false,ambiguous=false;
   Check("valid ordered pivot window accepted",P75DetectTwoByTwoPivot(window,5,0.01,has_high,has_low,ambiguous) && has_high && !has_low && !ambiguous);
   window[4].timestamp=window[3].timestamp;
   Check("duplicate/out-of-order pivot window rejected",!P75DetectTwoByTwoPivot(window,5,0.01,has_high,has_low,ambiguous));
   for(int k2=0;k2<5;k2++) MakeCandle("TEST",PERIOD_M15,(datetime)(2000+k2*60),highs[k2],lows[k2],9,window[k2]);
   window[4].high=15;
   Check("equal high disqualifies strict pivot",P75DetectTwoByTwoPivot(window,5,0.01,has_high,has_low,ambiguous) && !has_high);
   for(int k3=0;k3<5;k3++) MakeCandle("TEST",PERIOD_M15,(datetime)(3000+k3*60),10,5,7,window[k3]);
   window[2].high=12; window[2].low=3;
   Check("outside-bar dual pivot is ambiguous",P75DetectTwoByTwoPivot(window,5,0.01,has_high,has_low,ambiguous) && ambiguous && !has_high && !has_low);

   Check("first high is unclassified",P75ClassifyPivot(P75_SWING_HIGH,100,0,false,0.01)==P75_SWING_UNCLASSIFIED);
   Check("higher high classified HH",P75ClassifyPivot(P75_SWING_HIGH,105,100,true,0.01)==P75_SWING_HH);
   Check("lower high classified LH",P75ClassifyPivot(P75_SWING_HIGH,95,100,true,0.01)==P75_SWING_LH);
   Check("equal high remains neutral",P75ClassifyPivot(P75_SWING_HIGH,100.005,100,true,0.01)==P75_SWING_EQUAL_HIGH);
   Check("higher low classified HL",P75ClassifyPivot(P75_SWING_LOW,95,90,true,0.01)==P75_SWING_HL);
   Check("lower low classified LL",P75ClassifyPivot(P75_SWING_LOW,85,90,true,0.01)==P75_SWING_LL);
   Check("equal low remains neutral",P75ClassifyPivot(P75_SWING_LOW,90.005,90,true,0.01)==P75_SWING_EQUAL_LOW);

   Check("bullish BOS uses close above high",P75ClassifyBreak(P75_BIAS_BULLISH,P75_SWING_HIGH,false,false,101,100,0.01)==P75_EVENT_BULLISH_BOS);
   Check("bearish BOS uses close below low",P75ClassifyBreak(P75_BIAS_BEARISH,P75_SWING_LOW,false,false,99,100,0.01)==P75_EVENT_BEARISH_BOS);
   Check("bearish CHoCH breaks protected HL",P75ClassifyBreak(P75_BIAS_BULLISH,P75_SWING_LOW,true,false,99,100,0.01)==P75_EVENT_BEARISH_CHOCH);
   Check("bullish CHoCH breaks protected LH",P75ClassifyBreak(P75_BIAS_BEARISH,P75_SWING_HIGH,true,false,101,100,0.01)==P75_EVENT_BULLISH_CHOCH);
   Check("wick-only bullish cross is not a break",P75ClassifyBreak(P75_BIAS_BULLISH,P75_SWING_HIGH,false,false,100,100,0.01)==P75_EVENT_NONE);
   Check("already-broken swing cannot emit twice",P75ClassifyBreak(P75_BIAS_BULLISH,P75_SWING_HIGH,false,true,102,100,0.01)==P75_EVENT_NONE);
   Check("unknown bias has no BOS/CHoCH",P75ClassifyBreak(P75_BIAS_UNKNOWN,P75_SWING_HIGH,false,false,102,100,0.01)==P75_EVENT_NONE);

   CMarketStructureSeries m15_series,h1_series;
   m15_series.Initialize("TEST",PERIOD_M15,0.01);
   h1_series.Initialize("TEST",PERIOD_H1,0.01);
   P75StructureEvent events[];
   MakeCandle("TEST",PERIOD_M15,(datetime)5000,10,8,9,c);
   Check("M15 series accepts its candle",m15_series.Feed(c,true,events));
   P75Candle h1;
   MakeCandle("TEST",PERIOD_H1,(datetime)10000,20,18,19,h1);
   Check("H1 series accepts independent candle",h1_series.Feed(h1,true,events));
   Check("timeframe cursors remain independent",m15_series.LastProcessed()==(datetime)5000 && h1_series.LastProcessed()==(datetime)10000);
   MakeCandle("TEST",PERIOD_M15,(datetime)5000,10,8,9,c);
   Check("out-of-order repeated candle is rejected",!m15_series.Feed(c,true,events));

   double fixture_highs[14]={96,97,96,97,98,100,98,98,97,98,99,110,101,100};
   // Index 6 must stay above the intended HL at index 8. The earlier value
   // 93 invalidated that pivot and left the bullish fixture without an HL.
   double fixture_lows[14]={92,91,90,92,93,94,96,96,95,96,97,98,97,96};
   CMarketStructureSeries bull_series;
   bull_series.Initialize("TEST",PERIOD_M15,0.01);
   for(int f=0;f<14;f++)
     {
      double fixture_close=(fixture_highs[f]+fixture_lows[f])*0.5;
      MakeCandle("TEST",PERIOD_M15,(datetime)(20000+f*900),fixture_highs[f],fixture_lows[f],fixture_close,c);
      Check("bull structure fixture bar accepted",bull_series.Feed(c,true,events));
     }
   P75StructureSnapshot bull_snapshot;
   Check("HH plus HL confirms bullish bias",bull_series.Snapshot(bull_snapshot) && bull_snapshot.bias==P75_BIAS_BULLISH);
   Check("latest HL is protected",bull_series.Snapshot(bull_snapshot) && bull_snapshot.protected_swing_id==P75MakeSwingId("TEST",PERIOD_M15,(datetime)27200,P75_SWING_LOW));
   MakeCandle("TEST",PERIOD_M15,(datetime)32600,112,100,111,c);
   Check("state machine publishes bullish BOS",bull_series.Feed(c,true,events) && ArraySize(events)>0 && events[0].event_type==P75_EVENT_BULLISH_BOS);
   MakeCandle("TEST",PERIOD_M15,(datetime)33500,113,95,112,c);
   Check("broken HH does not publish duplicate BOS",bull_series.Feed(c,true,events) && ArraySize(events)==0);
   MakeCandle("TEST",PERIOD_M15,(datetime)34400,99,93,94,c);
   bool choch_published=bull_series.Feed(c,true,events);
   bool found_bearish_choch=false;
   for(int ev=0;ev<ArraySize(events);ev++)
      if(events[ev].event_type==P75_EVENT_BEARISH_CHOCH) found_bearish_choch=true;
   Check("state machine publishes bearish CHoCH",choch_published && found_bearish_choch);
   Check("CHoCH moves bias to unknown pending opposite pair",bull_series.Bias()==P75_BIAS_UNKNOWN && bull_series.TransitionPending());
   P75StructureSnapshot after_choch;
   Check("invalidated protected swing is cleared",bull_series.Snapshot(after_choch) && after_choch.protected_swing_id=="");

   // Index 6 must stay below the intended LH at index 8. The earlier value
   // 107 invalidated that pivot and left the bearish fixture without an LH.
   double bear_highs[14]={108,109,110,108,107,106,104,104,105,104,103,102,103,104};
   double bear_lows[14]={104,103,104,103,102,100,102,102,103,102,101,90,99,100};
   CMarketStructureSeries bear_series;
   bear_series.Initialize("TEST",PERIOD_M15,0.01);
   for(int b=0;b<14;b++)
     {
      double bear_close=(bear_highs[b]+bear_lows[b])*0.5;
      MakeCandle("TEST",PERIOD_M15,(datetime)(20000+b*900),bear_highs[b],bear_lows[b],bear_close,c);
      Check("bear structure fixture bar accepted",bear_series.Feed(c,true,events));
     }
   P75StructureSnapshot bear_snapshot;
   Check("LH plus LL confirms bearish bias",bear_series.Snapshot(bear_snapshot) && bear_snapshot.bias==P75_BIAS_BEARISH);
   Check("latest LH is protected",bear_series.Snapshot(bear_snapshot) && bear_snapshot.protected_swing_id==P75MakeSwingId("TEST",PERIOD_M15,(datetime)27200,P75_SWING_HIGH));
   MakeCandle("TEST",PERIOD_M15,(datetime)32600,91,88,89,c);
   Check("state machine publishes bearish BOS",bear_series.Feed(c,true,events) && ArraySize(events)>0 && events[0].event_type==P75_EVENT_BEARISH_BOS);
   MakeCandle("TEST",PERIOD_M15,(datetime)33500,107,104,106,c);
   bool bullish_choch_published=bear_series.Feed(c,true,events);
   bool found_bullish_choch=false;
   for(int bev=0;bev<ArraySize(events);bev++)
      if(events[bev].event_type==P75_EVENT_BULLISH_CHOCH) found_bullish_choch=true;
   Check("state machine publishes bullish CHoCH",bullish_choch_published && found_bullish_choch);
   Check("bullish CHoCH moves bearish bias to unknown",bear_series.Bias()==P75_BIAS_UNKNOWN && bear_series.TransitionPending());

   // Integration uses the real M2 cache for each available configured timeframe.
   CMarketDataEngine market_data;
   bool market_initialized=market_data.Initialize("Volatility 75 Index");
   Check("M2 MarketData initializes for V75",market_initialized);
   CMarketStructureEngine structure;
   bool structure_initialized=(market_initialized && structure.Initialize(market_data));
   Check("structure engine replays available M2 caches",structure_initialized);
   if(structure_initialized)
     {
      P75StructureSnapshot before_repeat_init;
      bool had_snapshot=structure.Snapshot(PERIOD_M15,before_repeat_init);
      bool repeated_init=structure.Initialize(market_data);
      P75StructureSnapshot after_repeat_init;
      bool kept_snapshot=structure.Snapshot(PERIOD_M15,after_repeat_init);
      Check("repeated initialization preserves existing timeframe state",
            repeated_init && had_snapshot && kept_snapshot &&
            before_repeat_init.last_closed_timestamp==after_repeat_init.last_closed_timestamp &&
            before_repeat_init.retained_swings==after_repeat_init.retained_swings &&
            before_repeat_init.bias==after_repeat_init.bias);
      for(int tf=0;tf<market_data.TimeframeCount();tf++)
        {
         P75StructureSnapshot snapshot;
         bool got=structure.Snapshot(market_data.TimeframeAt(tf),snapshot);
         bool aligned=(got && snapshot.last_closed_timestamp==market_data.LastProcessed(tf));
         Check("M2 cache and structure cursor align "+EnumToString(market_data.TimeframeAt(tf)),aligned);
         if(got)
            Print("M4_INTEGRATION symbol=",snapshot.symbol," timeframe=",EnumToString(snapshot.timeframe),
                  " closed_cursor=",TimeToString(snapshot.last_closed_timestamp)," retained_swings=",snapshot.retained_swings,
                  " bias=",P75StructureBiasName(snapshot.bias)," transition_pending=",snapshot.transition_pending);
        }
     }
   PrintFormat("PULSE75 M4 self-test finished: checks=%d failures=%d",g_checks,g_failures);
   if(g_failures==0) Print("PULSE75 M4 SELF-TEST PASSED; no orders submitted");
   else Print("PULSE75 M4 SELF-TEST FAILED");
  }
