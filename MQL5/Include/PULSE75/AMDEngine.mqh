#ifndef PULSE75_AMD_ENGINE_MQH
#define PULSE75_AMD_ENGINE_MQH

#include "AMDStateMachine.mqh"

class CAMDEngine
  {
private:
   CAMDStateMachine m_h4;
   bool m_initialized;
   string m_symbol;

public:
   CAMDEngine() { m_initialized=false; m_symbol=""; }

   bool Initialize(CMarketDataEngine &market_data,CMarketStructureEngine &structure)
     {
      if(m_initialized) return true;
      m_symbol=market_data.Symbol();
      if(m_symbol=="" || !m_h4.Initialize(market_data,structure)) return false;
      m_initialized=true;
      return true;
     }

   bool ProcessCandle(const P75Candle &candle,const P75StructureSnapshot &snapshot,
                      P75StructureEvent &structure_events[],const int structure_count,
                      P75AMDEvent &events[])
     {
      if(!m_initialized || candle.timeframe!=PERIOD_H4)
        { ArrayResize(events,0); return false; }
      return m_h4.Feed(candle,snapshot,structure_events,structure_count,events);
     }

   bool Snapshot(P75AMDSequence &sequence) const
     { return m_initialized && m_h4.Snapshot(sequence); }

   bool Ready() const { return m_initialized; }
   datetime LastProcessed() const { return m_h4.LastProcessed(); }
  };

#endif
