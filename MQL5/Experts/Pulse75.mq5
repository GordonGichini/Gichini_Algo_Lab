
#property strict
#property version   "1.00"
#property description "PULSE75 - Signal Intelligence Engine"

#include "..\Include\PULSE75\MarketData.mqh"
#include "..\Include\PULSE75\InstrumentRiskContext.mqh"
#include "..\Include\PULSE75\MarketStructure.mqh"
#include "..\Include\PULSE75\AMDEngine.mqh"
#include "..\Include\PULSE75\LiquidityFVGEngine.mqh"

input double InpRiskPercent       = 1.0;
input int    InpMaxActiveSetups   = 3;
input bool   InpEnableBuySignals  = true;
input bool   InpEnableSellSignals = true;
input int    InpM6EqualToleranceTicks = 1;
input int    InpM6MinimumClusterMembers = 2;
input int    InpM6MinimumSweepTicks = 1;
input int    InpM6ReclaimWindowBars = 1;
input int    InpM6MinimumFVGTicks = 1;
input int    InpM6LevelCapacity = 128;
input int    InpM6FVGCapacity = 256;

datetime g_lastBarTime = 0;
CMarketDataEngine g_marketData;
P75SeriesStatus g_lastLoggedStatus[5];
bool g_statusWasLogged[5];
P75InstrumentRiskSpec g_riskSpec;
CMarketStructureEngine g_marketStructure;
bool g_marketStructureReady=false;
CAMDEngine g_amd;
bool g_amdReady=false;
CM6Engine g_m6;
bool g_m6Ready=false;
string g_m6LastDiagnosticStatus[5];
bool g_m6DiagnosticWasLogged[5];

void M6ConfigFromInputs(P75M6Config &config)
{
   config.equal_tolerance_ticks=InpM6EqualToleranceTicks;
   config.minimum_cluster_members=InpM6MinimumClusterMembers;
   config.minimum_sweep_penetration_ticks=InpM6MinimumSweepTicks;
   config.reclaim_window_bars=InpM6ReclaimWindowBars;
   config.minimum_fvg_ticks=InpM6MinimumFVGTicks;
   config.level_capacity=InpM6LevelCapacity;
   config.fvg_capacity=InpM6FVGCapacity;
}

void LogStructureEvent(const P75StructureEvent &event)
{
   Print(
      "PULSE75 structure event: type=", P75StructureEventName(event.event_type),
      " symbol=", event.symbol,
      " timeframe=", EnumToString(event.timeframe),
      " swing_id=", event.swing_id,
      " swing_class=", P75SwingClassName(event.swing_class),
      " direction=", (event.direction==P75_SWING_HIGH ? "HIGH" : "LOW"),
      " pivot=", TimeToString(event.pivot_timestamp),
      " swing_confirm=", TimeToString(event.swing_confirmation_timestamp),
      " break_candle=", (event.break_candle_timestamp>0 ? TimeToString(event.break_candle_timestamp) : "n/a"),
      " confirmed_on=", TimeToString(event.confirmation_timestamp),
      " break_price=", DoubleToString(event.break_price,(int)SymbolInfoInteger(event.symbol,SYMBOL_DIGITS)),
      " prior=", P75StructureBiasName(event.prior_state),
      " state=", P75StructureBiasName(event.new_state),
      " reason=", P75StructureReasonName(event.reason_code),
      " event_id=", event.event_id
   );
}

void LogAMDEvent(const P75AMDEvent &event)
{
   Print("PULSE75 AMD event: state=",P75AMDStateName(event.state),
         " prior=",P75AMDStateName(event.previous_state),
         " direction=",P75AMDDirectionName(event.direction),
         " symbol=",event.symbol," timeframe=",EnumToString(event.timeframe),
         " sequence=",event.sequence_id,
         " range_low=",DoubleToString(event.range_low,(int)SymbolInfoInteger(event.symbol,SYMBOL_DIGITS)),
         " range_high=",DoubleToString(event.range_high,(int)SymbolInfoInteger(event.symbol,SYMBOL_DIGITS)),
         " transition_time=",TimeToString(event.transition_timestamp),
         " sweep_time=",(event.sweep_timestamp>0 ? TimeToString(event.sweep_timestamp) : "n/a"),
         " reclaim_time=",(event.reclaim_timestamp>0 ? TimeToString(event.reclaim_timestamp) : "n/a"),
         " distribution_break=",(event.distribution_break_timestamp>0 ? TimeToString(event.distribution_break_timestamp) : "n/a"),
         " reason=",P75AMDReasonName(event.reason_code),
         " m4_event=",event.m4_event_id,
         " price_pattern_hypothesis=",event.price_pattern_hypothesis);
}

void LogM6Event(const P75M6Event &event)
{
   Print("PULSE75 M6 event: kind=",P75M6EventName(event.kind),
         " symbol=",event.symbol," timeframe=",EnumToString(event.timeframe),
         " object=",event.object_id," candle=",TimeToString(event.candle_at),
         " price=",DoubleToString(event.price,(int)SymbolInfoInteger(event.symbol,SYMBOL_DIGITS)),
         " penetration_ticks=",DoubleToString(event.penetration_ticks,2),
         " level_state=",(int)event.level_state," fvg_state=",(int)event.fvg_state,
         " amd_context=",(event.timeframe==PERIOD_H4 ? P75AMDStateName(event.amd_state) : "n/a"),
         " price_pattern_hypothesis=",event.price_pattern_hypothesis);
}

void LogM6SeriesDiagnostics()
{
   for(int i=0;i<g_marketData.TimeframeCount();i++)
   {
      ENUM_TIMEFRAMES timeframe=g_marketData.TimeframeAt(i);
      string status=g_m6.StatusName(timeframe);
      if(g_m6DiagnosticWasLogged[i] && status==g_m6LastDiagnosticStatus[i]) continue;
      datetime lastClosed=g_m6.LastProcessed(timeframe);
      Print("PULSE75 M6 series status: symbol=",g_marketData.Symbol(),
            " timeframe=",EnumToString(timeframe),
            " ready=",g_m6.Ready(timeframe)," status=",status,
            " replayed_closed_bars=",g_m6.ReplayCount(timeframe),
            " last_processed_closed=",(lastClosed>0 ? TimeToString(lastClosed) : "n/a"),
            " liquidity_levels=",g_m6.LevelCount(timeframe),
            " fvg_records=",g_m6.FVGCount(timeframe));
      g_m6LastDiagnosticStatus[i]=status;
      g_m6DiagnosticWasLogged[i]=true;
   }
}

void LogM6CandleSummary(const P75Candle &candle,const bool processed,const bool timestampGap,
                        const P75M6Event &events[])
{
   int liquidityEvents=0, fvgTransitions=0, capacityWarnings=0, dataGapWarnings=0;
   for(int i=0;i<ArraySize(events);i++)
   {
      if(events[i].kind<=P75_M6_EVENT_LEVEL_UNAVAILABLE) liquidityEvents++;
      else if(events[i].kind>=P75_M6_EVENT_FVG_FORMED && events[i].kind<=P75_M6_EVENT_FVG_UNAVAILABLE) fvgTransitions++;
      if(events[i].kind==P75_M6_EVENT_CAPACITY_EXHAUSTED) capacityWarnings++;
      if(events[i].kind==P75_M6_EVENT_LEVEL_UNAVAILABLE || events[i].kind==P75_M6_EVENT_FVG_UNAVAILABLE) dataGapWarnings++;
   }
   string result=(processed ? "PROCESSED" : "REJECTED:"+g_m6.ProcessingReason(candle));
   Print("PULSE75 M6 candle: symbol=",candle.symbol,
         " timeframe=",EnumToString(candle.timeframe),
         " timestamp=",TimeToString(candle.timestamp),
         " result=",result,
         " timestamp_gap_detected=",timestampGap,
         " liquidity_levels=",g_m6.LevelCount(candle.timeframe),
         " fvg_records=",g_m6.FVGCount(candle.timeframe),
         " liquidity_events=",liquidityEvents,
         " fvg_transitions=",fvgTransitions,
         " capacity_warnings=",capacityWarnings,
         " data_gap_warnings=",dataGapWarnings);
}

void PollMarketData()
{
   g_marketData.Poll();
   // Register a timeframe once M2 finishes synchronizing it. Initialize() is
   // idempotent and leaves the pending M2 update tail for normal publication.
   bool structureWasReady=g_marketStructureReady;
   g_marketStructureReady=g_marketStructure.Initialize(g_marketData);
   if(g_marketStructureReady && !structureWasReady)
      Print("PULSE75 market-structure engine: synchronized series available.");
   if(g_marketStructureReady && !g_amdReady)
     {
      g_amdReady=g_amd.Initialize(g_marketData,g_marketStructure);
      if(g_amdReady)
         Print("PULSE75 AMD engine initialized on H4; output is descriptive price-pattern evidence.");
     }
   bool m6WasReady=g_m6Ready;
   P75M6Config m6Config; M6ConfigFromInputs(m6Config);
   g_m6Ready=g_m6.Initialize(g_marketData,g_marketStructure,m6Config);
   LogM6SeriesDiagnostics();
   if(g_m6Ready && !m6WasReady) Print("PULSE75 M6 coordinator active; per-timeframe readiness is reported separately.");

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
         if(g_marketStructureReady && g_marketStructure.IsReady(candle.timeframe))
         {
            P75StructureEvent structureEvents[];
            bool structureProcessed=g_marketStructure.ProcessCandle(candle,true,structureEvents);
            if(structureProcessed)
               for(int eventIndex=0;eventIndex<ArraySize(structureEvents);eventIndex++)
                  LogStructureEvent(structureEvents[eventIndex]);
            else
               Print("PULSE75 market structure rejected candle: ",candle.symbol," ",
                     EnumToString(candle.timeframe)," ",TimeToString(candle.timestamp));
            if(structureProcessed && g_amdReady && candle.timeframe==PERIOD_H4)
              {
               P75StructureSnapshot structureSnapshot;
               P75AMDEvent amdEvents[];
               if(g_marketStructure.Snapshot(PERIOD_H4,structureSnapshot) &&
                  g_amd.ProcessCandle(candle,structureSnapshot,structureEvents,
                                      ArraySize(structureEvents),amdEvents))
                  for(int amdIndex=0;amdIndex<ArraySize(amdEvents);amdIndex++)
                     LogAMDEvent(amdEvents[amdIndex]);
              }
            if(structureProcessed)
              {
               P75AMDSequence amdContext; ZeroMemory(amdContext);
               bool amdAvailable=(candle.timeframe==PERIOD_H4 && g_amdReady && g_amd.Snapshot(amdContext));
               datetime priorM6Closed=g_m6.LastProcessed(candle.timeframe);
               int timeframeSeconds=PeriodSeconds(candle.timeframe);
               bool timestampGap=(priorM6Closed>0 && timeframeSeconds>0 &&
                                  candle.timestamp-priorM6Closed!=timeframeSeconds);
               P75M6Event m6Events[];
               bool m6Processed=g_m6.ProcessCandle(candle,g_marketStructure,amdContext,amdAvailable,m6Events);
               LogM6CandleSummary(candle,m6Processed,timestampGap,m6Events);
               if(m6Processed)
                  for(int m6Index=0;m6Index<ArraySize(m6Events);m6Index++) LogM6Event(m6Events[m6Index]);
              }
         }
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
   else
   {
      g_marketStructureReady=g_marketStructure.Initialize(g_marketData);
      if(!g_marketStructureReady)
         Print("PULSE75 market-structure engine: no synchronized M2 series available; waiting for history.");
      for(int structureIndex=0;structureIndex<g_marketData.TimeframeCount();structureIndex++)
      {
         P75StructureSnapshot snapshot;
         if(g_marketStructureReady && g_marketStructure.Snapshot(g_marketData.TimeframeAt(structureIndex),snapshot))
            Print("PULSE75 market-structure state: ",EnumToString(snapshot.timeframe),
                  " closed_bars_through=",TimeToString(snapshot.last_closed_timestamp),
                  " retained_swings=",snapshot.retained_swings,
                  " bias=",P75StructureBiasName(snapshot.bias),
                  " insufficient_data=",(snapshot.retained_swings<4));
         else
            Print("PULSE75 market-structure insufficient data: ",EnumToString(g_marketData.TimeframeAt(structureIndex)),
                  " market_data_status=",g_marketData.StatusName(structureIndex));
      }
      if(g_marketStructureReady)
        {
         g_amdReady=g_amd.Initialize(g_marketData,g_marketStructure);
         if(g_amdReady)
           {
            P75AMDSequence amdSequence;
            if(g_amd.Snapshot(amdSequence))
               Print("PULSE75 AMD H4 state: ",P75AMDStateName(amdSequence.state),
                     " sequence=",amdSequence.id,
                     " range_low=",amdSequence.range_low," range_high=",amdSequence.range_high,
                     " duration_bars=",amdSequence.range_duration_bars,
                     " volatility_available=",amdSequence.volatility_available,
                     " interpretation=PRICE_PATTERN_HYPOTHESIS");
           }
         else
            Print("PULSE75 AMD H4 state: UNKNOWN; waiting for synchronized M2/M4 history.");
        }
   }
   P75M6Config m6Config; M6ConfigFromInputs(m6Config);
   g_m6Ready=g_m6.Initialize(g_marketData,g_marketStructure,m6Config);
   LogM6SeriesDiagnostics();
   if(g_m6Ready) Print("PULSE75 M6 coordinator active; per-timeframe readiness is reported separately.");
   else Print("PULSE75 M6 coordinator waiting; per-timeframe diagnostics show readiness blockers.");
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
