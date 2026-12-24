
#property strict
#property version   "1.00"
#property description "PULSE75 - Signal Intelligence Engine"

#include "..\Include\PULSE75\MarketData.mqh"
#include "..\Include\PULSE75\InstrumentRiskContext.mqh"

input double InpRiskPercent       = 1.0;
input int    InpMaxActiveSetups   = 3;
input bool   InpEnableBuySignals  = true;
input bool   InpEnableSellSignals = true;

datetime g_lastBarTime = 0;
CMarketDataEngine g_marketData;
P75SeriesStatus g_lastLoggedStatus[5];
bool g_statusWasLogged[5];
P75InstrumentRiskSpec g_riskSpec;

void PollMarketData()
{
   g_marketData.Poll();

   for(int seriesIndex = 0; seriesIndex < g_marketData.TimeframeCount(); seriesIndex++)
   {
      P75SeriesStatus currentStatus = g_marketData.StatusAt(seriesIndex);
      if(!g_statusWasLogged[seriesIndex] || currentStatus != g_lastLoggedStatus[seriesIndex])
      {
         Print(
            "PULSE75 market-data series state: ",
            EnumToString(g_marketData.TimeframeAt(seriesIndex)),
            " status=",
            g_marketData.StatusName(seriesIndex),
            " cached_closed_bars=",
            g_marketData.CachedCount(seriesIndex)
         );
         g_lastLoggedStatus[seriesIndex] = currentStatus;
         g_statusWasLogged[seriesIndex] = true;
      }

      for(int updateIndex = 0; updateIndex < g_marketData.UpdateCount(seriesIndex); updateIndex++)
      {
         P75Candle candle;
         if(!g_marketData.GetUpdate(seriesIndex, updateIndex, candle))
            continue;

         Print(
            "PULSE75 closed candle loaded: ",
            candle.symbol,
            " ",
            EnumToString(candle.timeframe),
            " ",
            TimeToString(candle.timestamp)
         );
      }
   }
}

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("==================================");
   Print("PULSE75 v0.1 INITIALIZING");
   Print("Operating mode: SIGNAL ONLY");
   Print("Symbol: ", _Symbol);
   Print("Chart timeframe: ", EnumToString(_Period));
   Print("Risk reference: ", InpRiskPercent, "%");
   Print("Maximum active setups: ", InpMaxActiveSetups);
   Print("Risk capital basis: ACCOUNT_EQUITY (M3 policy)");
   Print("==================================");

   double tickSize = SymbolInfoDouble(
      _Symbol, SYMBOL_TRADE_TICK_SIZE
   );

   double tickValue = SymbolInfoDouble(
      _Symbol, SYMBOL_TRADE_TICK_VALUE
   );

   double volumeMin = SymbolInfoDouble(
      _Symbol, SYMBOL_VOLUME_MIN
   );

   double volumeMax = SymbolInfoDouble(
      _Symbol, SYMBOL_VOLUME_MAX
   );

   double volumeStep = SymbolInfoDouble(
      _Symbol, SYMBOL_VOLUME_STEP
   );

   Print("SYMBOL SPECIFICATIONS");
   Print("Digits: ", (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
   Print("Point: ", _Point);
   Print("Tick size: ", tickSize);
   Print("Tick value: ", tickValue);
   Print("Minimum volume: ", volumeMin);
   Print("Maximum volume: ", volumeMax);
   Print("Volume step: ", volumeStep);
   if(P75LoadInstrumentRiskSpec(_Symbol,g_riskSpec))
      Print("Risk context ready; account currency: ",g_riskSpec.account_currency,
            ", profit currency: ",g_riskSpec.profit_currency,
            ", calc mode: ",g_riskSpec.calculation_mode);
   else
      Print("WARNING: Risk context unavailable; hypothetical risk calculations will be rejected.");

   if(tickSize <= 0 || tickValue <= 0)
      Print("WARNING: Verify tick specifications before risk calculations.");

   g_lastBarTime = iTime(_Symbol, _Period, 0);

   if(!g_marketData.Initialize(_Symbol))
      Print("PULSE75 market-data engine: symbol unavailable: ", _Symbol);
   for(int seriesIndex = 0; seriesIndex < g_marketData.TimeframeCount(); seriesIndex++)
   {
      g_lastLoggedStatus[seriesIndex] = g_marketData.StatusAt(seriesIndex);
      g_statusWasLogged[seriesIndex] = true;
   }
   EventSetTimer(1);

   Print("PULSE75 INITIALIZED SUCCESSFULLY");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   Print("PULSE75 stopped. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Timer fallback for independent timeframe polling                |
//+------------------------------------------------------------------+
void OnTimer()
{
   PollMarketData();
}

//+------------------------------------------------------------------+
//| Main tick handler                                                |
//+------------------------------------------------------------------+
void OnTick()
{
   PollMarketData();

   datetime currentBarTime = iTime(_Symbol, _Period, 0);

   if(currentBarTime == 0)
      return;

   if(currentBarTime != g_lastBarTime)
   {
      g_lastBarTime = currentBarTime;

      Print(
         "New candle detected: ",
         TimeToString(currentBarTime)
      );

   }
}
