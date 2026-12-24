#ifndef PULSE75_LIQUIDITY_FVG_ENGINE_MQH
#define PULSE75_LIQUIDITY_FVG_ENGINE_MQH

#include "FVGEngine.mqh"

class CM6Engine
  {
private:
   string m_symbol;
   double m_tick;
   P75M6Config m_config;
   CLiquidityEngine m_liquidity[P75_TIMEFRAME_COUNT];
   CFVGEngine m_fvg[P75_TIMEFRAME_COUNT];
   datetime m_last[P75_TIMEFRAME_COUNT];
   int m_swing_cursor[P75_TIMEFRAME_COUNT];
   bool m_ready[P75_TIMEFRAME_COUNT];
   string m_status[P75_TIMEFRAME_COUNT];
   int m_replay_count[P75_TIMEFRAME_COUNT];

   int FindSlot(const ENUM_TIMEFRAMES timeframe) const
     { for(int i=0;i<P75_TIMEFRAME_COUNT;i++) if(timeframe==m_timeframes[i]) return i; return -1; }
   int FindSeries(const ENUM_TIMEFRAMES timeframe) const
     { for(int i=0;i<P75_TIMEFRAME_COUNT;i++) if(m_ready[i] && timeframe==m_timeframes[i]) return i; return -1; }
   ENUM_TIMEFRAMES m_timeframes[P75_TIMEFRAME_COUNT];

   bool FeedCore(const int index,const P75Candle &candle,P75Swing &confirmed_swings[],
                 const int swing_count,const bool publish,P75M6Event &events[])
     {
      if(index<0 || index>=P75_TIMEFRAME_COUNT || !m_ready[index] || m_status[index]!="READY" || !candle.valid ||
         candle.symbol!=m_symbol || candle.timeframe!=m_timeframes[index] ||
         (m_last[index]>0 && candle.timestamp<=m_last[index])) return false;
      int seconds=PeriodSeconds(candle.timeframe);
      if(m_last[index]>0 && candle.timestamp-m_last[index]!=seconds)
        { m_liquidity[index].MarkGap(candle.timestamp,events); }
      m_liquidity[index].Process(candle,events);
      m_fvg[index].Process(candle,events);
      // Swing confirmations produced by M4 on this candle enter only after
      // the candle's existing liquidity levels have been evaluated.
      for(int i=0;i<swing_count;i++)
        {
         if(confirmed_swings[i].confirmation_candle_timestamp==candle.timestamp)
            m_liquidity[index].AddSwing(confirmed_swings[i],events);
        }
      m_last[index]=candle.timestamp;
      if(!publish) ArrayResize(events,0);
      return true;
     }

   bool FeedInternal(const int index,const P75Candle &candle,CMarketStructureEngine &structure,
                     const bool publish,P75M6Event &events[])
     {
      ArrayResize(events,0);
      if(index<0 || index>=P75_TIMEFRAME_COUNT || !m_ready[index] || m_status[index]!="READY" || !candle.valid ||
         candle.symbol!=m_symbol || candle.timeframe!=m_timeframes[index] ||
         (m_last[index]>0 && candle.timestamp<=m_last[index])) return false;
      P75Swing confirmed[];
      int swing_count=structure.SwingCount(candle.timeframe);
      while(m_swing_cursor[index]<swing_count)
        {
         P75Swing swing;
         if(!structure.GetSwing(candle.timeframe,m_swing_cursor[index],swing)) break;
         if(swing.confirmation_candle_timestamp>candle.timestamp) break;
         m_swing_cursor[index]++;
         if(swing.confirmation_candle_timestamp==candle.timestamp)
           {
            int n=ArraySize(confirmed);
            if(ArrayResize(confirmed,n+1)==n+1) confirmed[n]=swing;
           }
        }
      return FeedCore(index,candle,confirmed,ArraySize(confirmed),publish,events);
     }

   bool ValidConfig(const P75M6Config &config) const
     {
      return (config.level_capacity>=1 && config.level_capacity<=128 &&
              config.fvg_capacity>=1 && config.fvg_capacity<=256 &&
              config.minimum_cluster_members>=2 && config.equal_tolerance_ticks>=0 &&
              config.minimum_sweep_penetration_ticks>=1 && config.reclaim_window_bars>=0 &&
              config.minimum_fvg_ticks>=1);
     }

public:
   CM6Engine()
     {
      m_symbol=""; m_tick=0;
      m_timeframes[0]=PERIOD_W1; m_timeframes[1]=PERIOD_D1; m_timeframes[2]=PERIOD_H4;
      m_timeframes[3]=PERIOD_H1; m_timeframes[4]=PERIOD_M15;
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
        { m_ready[i]=false; m_last[i]=0; m_swing_cursor[i]=0; m_status[i]="NOT_INITIALIZED"; m_replay_count[i]=0; }
     }
   bool Initialize(CMarketDataEngine &market_data,CMarketStructureEngine &structure,const P75M6Config &config)
     {
      string symbol=market_data.Symbol();
      if(symbol=="")
        { for(int i=0;i<P75_TIMEFRAME_COUNT;i++) m_status[i]="SYMBOL_UNAVAILABLE"; return false; }
      if(m_symbol!="" && m_symbol!=symbol)
        { for(int i=0;i<P75_TIMEFRAME_COUNT;i++) { m_ready[i]=false; m_last[i]=0; m_swing_cursor[i]=0; m_replay_count[i]=0; m_status[i]="SYMBOL_CHANGED"; } }
      m_symbol=symbol;
      if(!SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE,m_tick) || !MathIsValidNumber(m_tick) || m_tick<=0)
        { for(int i=0;i<P75_TIMEFRAME_COUNT;i++) if(!m_ready[i]) m_status[i]="INVALID_TICK_SIZE"; return false; }
      if(!ValidConfig(config))
        { for(int i=0;i<P75_TIMEFRAME_COUNT;i++) if(!m_ready[i]) m_status[i]="INVALID_CONFIGURATION"; return false; }
      m_config=config;
      int ready=0;
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
        {
         int md_index=i;
         if(market_data.TimeframeAt(md_index)!=m_timeframes[i]) { m_status[i]="TIMEFRAME_MAPPING_ERROR"; continue; }
         if(m_ready[i])
           {
            if(market_data.StatusAt(md_index)!=P75_SERIES_READY)
               m_status[i]="MARKET_DATA_"+market_data.StatusName(md_index);
            else if(!structure.IsReady(m_timeframes[i])) m_status[i]="STRUCTURE_UNAVAILABLE";
            else m_status[i]="READY";
            ready++; continue;
           }
         if(market_data.StatusAt(md_index)!=P75_SERIES_READY)
           { m_status[i]="MARKET_DATA_"+market_data.StatusName(md_index); continue; }
         if(!structure.IsReady(m_timeframes[i])) { m_status[i]="STRUCTURE_UNAVAILABLE"; continue; }
         if(!m_liquidity[i].Initialize(m_symbol,m_timeframes[i],m_tick,m_config) ||
            !m_fvg[i].Initialize(m_symbol,m_timeframes[i],m_tick,m_config))
           { m_status[i]="SERIES_ENGINE_INITIALIZATION_FAILED"; continue; }
         m_ready[i]=true;
         m_status[i]="READY";
         int replay=market_data.CachedCount(md_index)-market_data.UpdateCount(md_index);
         if(replay<0) replay=0;
         for(int j=0;j<replay;j++)
           {
            P75Candle candle; P75M6Event discarded[];
            if(!market_data.GetCached(md_index,j,candle) || !FeedInternal(i,candle,structure,false,discarded))
              { m_ready[i]=false; m_status[i]="STARTUP_REPLAY_FAILED"; break; }
            m_replay_count[i]++;
           }
         if(m_ready[i]) { m_status[i]="READY"; ready++; }
         else { m_last[i]=0; m_swing_cursor[i]=0; m_replay_count[i]=0; }
        }
      return (ready>0);
     }
   bool ProcessCandle(const P75Candle &candle,CMarketStructureEngine &structure,
                      const P75AMDSequence &amd,const bool amd_available,P75M6Event &events[])
     {
      ArrayResize(events,0);
      int index=FindSeries(candle.timeframe); if(index<0) return false;
      bool ok=FeedInternal(index,candle,structure,true,events);
      if(ok && candle.timeframe==PERIOD_H4 && amd_available)
         for(int i=0;i<ArraySize(events);i++) events[i].amd_state=amd.state;
      return ok;
     }
   string ProcessingReason(const P75Candle &candle) const
     {
      int i=FindSlot(candle.timeframe);
      if(i<0) return "UNSUPPORTED_TIMEFRAME";
      if(!m_ready[i]) return m_status[i];
      if(m_status[i]!="READY") return m_status[i];
      if(!candle.valid) return "INVALID_CANDLE";
      if(candle.symbol!=m_symbol) return "SYMBOL_MISMATCH";
      if(candle.timestamp<=m_last[i]) return "DUPLICATE_OR_OUT_OF_ORDER";
      return "PROCESSING_REJECTED";
     }
   int LevelCount(const ENUM_TIMEFRAMES timeframe) const
     { int i=FindSeries(timeframe); return (i<0 ? 0 : m_liquidity[i].Count()); }
   int FVGCount(const ENUM_TIMEFRAMES timeframe) const
     { int i=FindSeries(timeframe); return (i<0 ? 0 : m_fvg[i].Count()); }
   bool GetLevel(const ENUM_TIMEFRAMES timeframe,const int record_index,P75LiquidityLevel &level) const
     { int i=FindSeries(timeframe); return (i>=0 && m_liquidity[i].Get(record_index,level)); }
   bool GetFVG(const ENUM_TIMEFRAMES timeframe,const int record_index,P75FVGRecord &record) const
     { int i=FindSeries(timeframe); return (i>=0 && m_fvg[i].Get(record_index,record)); }
   bool Ready(const ENUM_TIMEFRAMES timeframe) const
     { int i=FindSlot(timeframe); return (i>=0 && m_ready[i] && m_status[i]=="READY"); }
   string StatusName(const ENUM_TIMEFRAMES timeframe) const
     { int i=FindSlot(timeframe); return (i<0 ? "UNSUPPORTED_TIMEFRAME" : m_status[i]); }
   int ReplayCount(const ENUM_TIMEFRAMES timeframe) const
     { int i=FindSlot(timeframe); return (i<0 ? 0 : m_replay_count[i]); }
   datetime LastProcessed(const ENUM_TIMEFRAMES timeframe) const
     { int i=FindSlot(timeframe); return (i<0 ? 0 : m_last[i]); }

#ifdef PULSE75_M6_TESTING
   bool InitializeTest(const string symbol,const double tick,const P75M6Config &config)
     {
      if(symbol=="" || !MathIsValidNumber(tick) || tick<=0 || !ValidConfig(config)) return false;
      m_symbol=symbol; m_tick=tick; m_config=config;
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
        {
         m_ready[i]=m_liquidity[i].Initialize(symbol,m_timeframes[i],tick,config) &&
                    m_fvg[i].Initialize(symbol,m_timeframes[i],tick,config);
         m_last[i]=0; m_swing_cursor[i]=0; m_replay_count[i]=0;
         m_status[i]=(m_ready[i] ? "READY" : "TEST_SERIES_INITIALIZATION_FAILED");
        }
      return (m_ready[0] && m_ready[1] && m_ready[2] && m_ready[3] && m_ready[4]);
     }
   bool ReplayTestRecords(const ENUM_TIMEFRAMES timeframe,P75Candle &candles[],P75Swing &swings[],
                          P75M6Event &published_events[])
     {
      ArrayResize(published_events,0); int index=FindSeries(timeframe); if(index<0) return false;
      for(int i=0;i<ArraySize(candles);i++)
        {
         P75M6Event discarded[];
         if(!FeedCore(index,candles[i],swings,ArraySize(swings),false,discarded)) return false;
         m_replay_count[index]++;
        }
      return true;
     }
   bool ProcessTestCandle(const P75Candle &candle,P75Swing &swings[],P75M6Event &events[])
     {
      ArrayResize(events,0); int index=FindSeries(candle.timeframe); if(index<0) return false;
      return FeedCore(index,candle,swings,ArraySize(swings),true,events);
     }
#endif
  };

#endif
