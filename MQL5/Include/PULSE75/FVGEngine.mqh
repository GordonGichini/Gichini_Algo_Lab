#ifndef PULSE75_FVG_ENGINE_MQH
#define PULSE75_FVG_ENGINE_MQH

#include "M6Types.mqh"
#include "LiquidityEngine.mqh"

class CFVGEngine
  {
private:
   string m_symbol;
   ENUM_TIMEFRAMES m_timeframe;
   double m_tick;
   P75M6Config m_config;
   P75FVGRecord m_records[256];
   int m_count;
   P75Candle m_first, m_second;
   bool m_have_first, m_have_second;
   datetime m_last;

   void Emit(P75M6Event &events[],const P75M6EventKind kind,const P75FVGRecord &r,
             const datetime at,const P75M6FVGState prior)
     {
      P75M6Event e; ZeroMemory(e); e.id=StringFormat("%s|%d|%I64d",r.id,(int)kind,(long)at);
      e.object_id=r.id; e.symbol=m_symbol; e.timeframe=m_timeframe; e.kind=kind; e.candle_at=at;
      e.price=(kind==P75_M6_EVENT_FVG_CE_REACHED ? r.ce : (kind==P75_M6_EVENT_FVG_FILLED ? (r.direction==P75_M6_FVG_BULLISH ? r.lower : r.upper) : r.ce));
      e.prior_fvg_state=prior; e.fvg_state=r.state; e.amd_state=P75_AMD_UNKNOWN;
      e.price_pattern_hypothesis=true; P75M6AppendEvent(events,e);
     }
   void EmitCapacity(P75M6Event &events[],const string id,const datetime at)
     {
      P75M6Event e; ZeroMemory(e); e.id=StringFormat("M6CAP|%s|%s|F|%I64d|%s",m_symbol,EnumToString(m_timeframe),(long)at,id);
      e.object_id=id; e.symbol=m_symbol; e.timeframe=m_timeframe; e.kind=P75_M6_EVENT_CAPACITY_EXHAUSTED;
      e.candle_at=at; e.amd_state=P75_AMD_UNKNOWN; e.price_pattern_hypothesis=true; P75M6AppendEvent(events,e);
     }
   void RemoveAt(const int index)
     { for(int i=index+1;i<m_count;i++) m_records[i-1]=m_records[i]; m_count--; }
   bool EnsureCapacity()
     {
      if(m_count<m_config.fvg_capacity) return true;
      for(int i=0;i<m_count;i++)
         if(m_records[i].state==P75_M6_FVG_FILLED || m_records[i].state==P75_M6_FVG_INVALIDATED ||
            m_records[i].state==P75_M6_FVG_UNAVAILABLE) { RemoveAt(i); return true; }
      return false;
     }
   bool OnGrid(const double price) const
     { double q=price/m_tick; return MathAbs(q-MathRound(q))<=1e-7; }
   bool IdExists(const string id) const
     { for(int i=0;i<m_count;i++) if(m_records[i].id==id) return true; return false; }
public:
   CFVGEngine()
     { m_symbol=""; m_timeframe=PERIOD_CURRENT; m_tick=0; m_count=0; m_have_first=false; m_have_second=false; m_last=0; }
   bool Initialize(const string symbol,const ENUM_TIMEFRAMES timeframe,const double tick,const P75M6Config &config)
     {
      if(symbol=="" || !MathIsValidNumber(tick) || tick<=0 || config.fvg_capacity<1 ||
         config.fvg_capacity>256 || config.minimum_fvg_ticks<1 || config.equal_tolerance_ticks<0 ||
         config.minimum_cluster_members<2 || config.minimum_sweep_penetration_ticks<1 || config.reclaim_window_bars<0) return false;
      m_symbol=symbol; m_timeframe=timeframe; m_tick=tick; m_config=config; m_count=0;
      m_have_first=false; m_have_second=false; m_last=0; return true;
     }
   int Count() const { return m_count; }
   bool Get(const int index,P75FVGRecord &record) const
     { if(index<0 || index>=m_count) return false; record=m_records[index]; return true; }

   void Process(const P75Candle &candle,P75M6Event &events[])
     {
      if(!candle.valid || candle.symbol!=m_symbol || candle.timeframe!=m_timeframe || candle.timestamp<=m_last) return;
      int seconds=PeriodSeconds(m_timeframe);
      if(m_last>0 && candle.timestamp-m_last!=seconds)
        {
         for(int i=0;i<m_count;i++)
            if(m_records[i].state==P75_M6_FVG_ACTIVE || m_records[i].state==P75_M6_FVG_MITIGATED || m_records[i].state==P75_M6_FVG_CE_REACHED)
              { P75M6FVGState prior=m_records[i].state; m_records[i].state=P75_M6_FVG_UNAVAILABLE; Emit(events,P75_M6_EVENT_FVG_UNAVAILABLE,m_records[i],candle.timestamp,prior); }
         m_have_first=false; m_have_second=false;
        }
      // Existing zones are updated before a new zone can be formed.
      for(int i=0;i<m_count;i++)
        {
         P75FVGRecord r=m_records[i];
         if(r.state==P75_M6_FVG_FILLED || r.state==P75_M6_FVG_INVALIDATED || r.state==P75_M6_FVG_UNAVAILABLE || candle.timestamp<=r.confirmation_at) continue;
         bool overlaps=(candle.high>=r.lower && candle.low<=r.upper);
         if(overlaps && r.state==P75_M6_FVG_ACTIVE)
           { P75M6FVGState prior=r.state; r.state=P75_M6_FVG_MITIGATED; r.mitigated_at=candle.timestamp; m_records[i]=r; Emit(events,P75_M6_EVENT_FVG_MITIGATED,r,candle.timestamp,prior); }
         bool ce=(r.direction==P75_M6_FVG_BULLISH ? (candle.high>=r.lower && candle.low<=r.ce) :
                                                   (candle.low<=r.upper && candle.high>=r.ce));
         if(ce && (r.state==P75_M6_FVG_ACTIVE || r.state==P75_M6_FVG_MITIGATED))
           { P75M6FVGState prior=r.state; r.state=P75_M6_FVG_CE_REACHED; r.ce_at=candle.timestamp; m_records[i]=r; Emit(events,P75_M6_EVENT_FVG_CE_REACHED,r,candle.timestamp,prior); }
         bool filled=(r.direction==P75_M6_FVG_BULLISH ? (candle.high>=r.lower && candle.low<=r.lower) :
                                                      (candle.low<=r.upper && candle.high>=r.upper));
         if(filled && (r.state==P75_M6_FVG_ACTIVE || r.state==P75_M6_FVG_MITIGATED || r.state==P75_M6_FVG_CE_REACHED))
           { P75M6FVGState prior=r.state; r.state=P75_M6_FVG_FILLED; r.filled_at=candle.timestamp; m_records[i]=r; Emit(events,P75_M6_EVENT_FVG_FILLED,r,candle.timestamp,prior); }
         bool invalid=(r.direction==P75_M6_FVG_BULLISH ? candle.close<r.lower-m_tick*0.5 : candle.close>r.upper+m_tick*0.5);
         if(invalid && r.state!=P75_M6_FVG_INVALIDATED)
           { P75M6FVGState prior=r.state; r.state=P75_M6_FVG_INVALIDATED; r.invalidated_at=candle.timestamp; m_records[i]=r; Emit(events,P75_M6_EVENT_FVG_INVALIDATED,r,candle.timestamp,prior); }
        }
      if(m_have_first && m_have_second && candle.timestamp-m_second.timestamp==seconds &&
         m_second.timestamp-m_first.timestamp==seconds)
        {
         int direction=0; double lower=0,upper=0;
         if(candle.low>m_first.high) { direction=P75_M6_FVG_BULLISH; lower=m_first.high; upper=candle.low; }
         else if(candle.high<m_first.low) { direction=P75_M6_FVG_BEARISH; lower=candle.high; upper=m_first.low; }
         double width=upper-lower;
         if(direction!=0 && width+ m_tick*1e-10>=m_config.minimum_fvg_ticks*m_tick && width>0 && OnGrid(lower) && OnGrid(upper))
           {
            string id=P75M6MakeFVGId(m_first,m_second,candle,direction);
            if(!IdExists(id) && EnsureCapacity())
              {
               P75FVGRecord r; ZeroMemory(r); r.id=id; r.symbol=m_symbol; r.timeframe=m_timeframe;
               r.direction=(P75M6FVGDirection)direction; r.state=P75_M6_FVG_ACTIVE;
               r.lower=lower; r.upper=upper; r.ce=lower+width/2.0; r.width=width;
               r.first_at=m_first.timestamp; r.middle_at=m_second.timestamp; r.third_at=candle.timestamp; r.confirmation_at=candle.timestamp;
               m_records[m_count++]=r; Emit(events,P75_M6_EVENT_FVG_FORMED,r,candle.timestamp,P75_M6_FVG_ACTIVE);
              }
            else if(!IdExists(id)) EmitCapacity(events,id,candle.timestamp);
           }
        }
      m_first=m_second; m_have_first=m_have_second; m_second=candle; m_have_second=true; m_last=candle.timestamp;
     }
  };

#endif
