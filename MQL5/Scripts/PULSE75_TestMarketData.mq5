#property strict
#property script_show_inputs
#property description "Deterministic unit checks for the PULSE75 market-data helpers"

#include "..\Include\PULSE75\MarketData.mqh"

int g_checks=0;
int g_failures=0;

void Check(const bool condition,const string name)
  {
   g_checks++;
   if(condition)
      Print("PASS: ",name);
   else
     {
      g_failures++;
      Print("FAIL: ",name);
     }
  }

void MakeRate(const datetime timestamp,
              const double open_price,
              const double high_price,
              const double low_price,
              const double close_price,
              MqlRates &rate)
  {
   rate.time=timestamp;
   rate.open=open_price;
   rate.high=high_price;
   rate.low=low_price;
   rate.close=close_price;
   rate.tick_volume=1;
   rate.spread=2;
   rate.real_volume=0;
  }

void OnStart()
  {
   CMarketDataEngine engine;
   Check(engine.TimeframeCount()==5,"engine exposes five timeframes");
   Check(engine.TimeframeAt(0)==PERIOD_W1,"W1 timeframe slot");
   Check(engine.TimeframeAt(1)==PERIOD_D1,"D1 timeframe slot");
   Check(engine.TimeframeAt(2)==PERIOD_H4,"H4 timeframe slot");
   Check(engine.TimeframeAt(3)==PERIOD_H1,"H1 timeframe slot");
   Check(engine.TimeframeAt(4)==PERIOD_M15,"M15 timeframe slot");

   MqlRates rates[P75_MARKET_DATA_CACHE_SIZE];
   MakeRate((datetime)1000,10.0,12.0,9.0,11.0,rates[0]);
   MakeRate((datetime)1060,11.0,13.0,10.0,12.0,rates[1]);
   MakeRate((datetime)1120,12.0,14.0,11.0,13.0,rates[2]);
   Check(P75IsValidRate(rates[0]),"valid OHLC record accepted");
   MqlRates invalid_ohlc;
   MakeRate((datetime)1180,10.0,9.0,8.0,9.0,invalid_ohlc);
   Check(!P75IsValidRate(invalid_ohlc),"invalid OHLC record rejected");
   MqlRates invalid_volume;
   MakeRate((datetime)1180,10.0,12.0,9.0,11.0,invalid_volume);
   invalid_volume.tick_volume=-1;
   Check(!P75IsValidRate(invalid_volume),"negative volume rejected");

   Check(P75RatesOrderedOldestFirst(rates,3),"oldest-first rates accepted");
   MqlRates unordered[3];
   unordered[0]=rates[1];
   unordered[1]=rates[0];
   unordered[2]=rates[2];
   Check(!P75RatesOrderedOldestFirst(unordered,3),"out-of-order rates rejected");
   MqlRates duplicate[3];
   duplicate[0]=rates[0];
   duplicate[1]=rates[1];
   duplicate[2]=rates[1];
   Check(!P75RatesOrderedOldestFirst(duplicate,3),"duplicate timestamp rejected");

   Check(P75FindRateTimestamp(rates,3,(datetime)1060)==1,
         "cursor found within copied recovery window");
   Check(P75FindRateTimestamp(rates,3,(datetime)900)==-1,
         "cursor outside copied recovery window reported missing");
   for(int i=0;i<P75_MARKET_DATA_CACHE_SIZE;i++)
      MakeRate((datetime)(100000+i*60),10.0,12.0,9.0,11.0,rates[i]);
   Check(P75FindRateTimestamp(rates,P75_MARKET_DATA_CACHE_SIZE,rates[0].time)==0,
         "cursor at oldest retained bar is recoverable within 256 bars");
   Check(P75FindRateTimestamp(rates,P75_MARKET_DATA_CACHE_SIZE,
                              (datetime)(rates[0].time-60))==-1,
         "cursor older than 256-bar window requests explicit recovery");
   Check(P75IsNewClosedTimestamp((datetime)1180,(datetime)1120),
         "strictly newer closed timestamp accepted");
   Check(!P75IsNewClosedTimestamp((datetime)1120,(datetime)1120),
         "repeated timestamp is not republished");
   Check(!P75IsNewClosedTimestamp((datetime)0,(datetime)1120),
         "unavailable timestamp is not published");
   datetime m15_cursor=(datetime)1120;
   datetime h1_cursor=(datetime)1000;
   if(P75IsNewClosedTimestamp((datetime)1180,m15_cursor))
      m15_cursor=(datetime)1180;
   Check(m15_cursor==(datetime)1180 && h1_cursor==(datetime)1000,
         "timeframe cursors progress independently");
   bool first_event=P75IsNewClosedTimestamp((datetime)1240,m15_cursor);
   if(first_event)
      m15_cursor=(datetime)1240;
   bool repeated_event=P75IsNewClosedTimestamp((datetime)1240,m15_cursor);
   Check(first_event && !repeated_event,
         "repeated timer/tick observation publishes once");

   Check(P75ClassifyCopyResult(-1,false,false,0)==P75_SERIES_SYNCING,
         "failed request while unsynchronized is syncing");
   Check(P75ClassifyCopyResult(2,true,false,10)==P75_SERIES_SYNCING,
         "partial positive copy while unsynchronized remains syncing");
   Check(P75ClassifyCopyResult(0,true,true,1)==P75_SERIES_EMPTY,
         "synchronized series with no closed bars is empty");
   Check(P75ClassifyCopyResult(0,true,true,10)==P75_SERIES_SYNCING,
         "zero result with available series history remains syncing");
   Check(P75ClassifyCopyResult(-1,true,true,10)==P75_SERIES_ERROR,
         "failed synchronized request with history is an error");
   Check(P75ClassifyCopyResult(3,true,true,10)==P75_SERIES_READY,
         "synchronized positive copy is ready");

   PrintFormat("PULSE75 M2 self-test finished: checks=%d failures=%d",
               g_checks,g_failures);
   if(g_failures>0)
      Print("PULSE75 M2 SELF-TEST FAILED");
   else
      Print("PULSE75 M2 SELF-TEST PASSED");
  }
