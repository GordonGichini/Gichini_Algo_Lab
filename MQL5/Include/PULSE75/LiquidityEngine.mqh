#ifndef PULSE75_LIQUIDITY_ENGINE_MQH
#define PULSE75_LIQUIDITY_ENGINE_MQH

#include "M6Types.mqh"

void P75M6AppendEvent(P75M6Event &events[],const P75M6Event &event)
  { int n=ArraySize(events); if(ArrayResize(events,n+1)==n+1) events[n]=event; }

class CLiquidityEngine
  {
private:
   string m_symbol;
   ENUM_TIMEFRAMES m_timeframe;
   double m_tick;
   P75M6Config m_config;
   P75LiquidityLevel m_levels[128];
   int m_count;

   void Emit(P75M6Event &events[],const P75M6EventKind kind,const P75LiquidityLevel &level,
             const datetime at,const double price,const double penetration,
             const P75M6LevelState prior)
     {
      P75M6Event e; ZeroMemory(e); e.id=StringFormat("%s|%d|%I64d",level.id,(int)kind,(long)at);
      e.object_id=level.id; e.symbol=m_symbol; e.timeframe=m_timeframe; e.kind=kind;
      e.candle_at=at; e.known_at=level.known_at; e.price=price; e.penetration_ticks=penetration;
      e.prior_level_state=prior; e.level_state=level.state; e.amd_state=P75_AMD_UNKNOWN;
      e.price_pattern_hypothesis=true; P75M6AppendEvent(events,e);
     }
   void EmitCapacity(P75M6Event &events[],const string swing_id,const datetime at)
     {
      P75M6Event e; ZeroMemory(e); e.id=StringFormat("M6CAP|%s|%s|L|%I64d|%s",m_symbol,EnumToString(m_timeframe),(long)at,swing_id);
      e.object_id=swing_id; e.symbol=m_symbol; e.timeframe=m_timeframe; e.kind=P75_M6_EVENT_CAPACITY_EXHAUSTED;
      e.candle_at=at; e.amd_state=P75_AMD_UNKNOWN; e.price_pattern_hypothesis=true; P75M6AppendEvent(events,e);
     }
   int Find(const string id) const
     { for(int i=0;i<m_count;i++) if(m_levels[i].id==id) return i; return -1; }
   bool IsHigh(const P75M6LevelType type) const
     { return type==P75_M6_BSL || type==P75_M6_EQH; }
   void RemoveAt(const int index)
     { for(int i=index+1;i<m_count;i++) m_levels[i-1]=m_levels[i]; m_count--; }
   bool EnsureCapacity()
     {
      if(m_count<m_config.level_capacity) return true;
      for(int i=0;i<m_count;i++)
         if(m_levels[i].state==P75_M6_LEVEL_SWEPT || m_levels[i].state==P75_M6_LEVEL_BROKEN ||
            m_levels[i].state==P75_M6_LEVEL_UNAVAILABLE) { RemoveAt(i); return true; }
      return false;
     }
public:
   CLiquidityEngine() { m_symbol=""; m_timeframe=PERIOD_CURRENT; m_tick=0; m_count=0; }
   bool Initialize(const string symbol,const ENUM_TIMEFRAMES timeframe,const double tick,
                   const P75M6Config &config)
     {
      if(symbol=="" || !MathIsValidNumber(tick) || tick<=0 || config.level_capacity<1 ||
         config.level_capacity>128 || config.minimum_cluster_members<2 ||
         config.equal_tolerance_ticks<0 || config.minimum_fvg_ticks<1 ||
         config.reclaim_window_bars<0 || config.minimum_sweep_penetration_ticks<1) return false;
      m_symbol=symbol; m_timeframe=timeframe; m_tick=tick; m_config=config; m_count=0; return true;
     }
   int Count() const { return m_count; }
   bool Get(const int index,P75LiquidityLevel &level) const
     { if(index<0 || index>=m_count) return false; level=m_levels[index]; return true; }

   bool AddSwing(const P75Swing &swing,P75M6Event &events[])
     {
      if(!swing.valid || swing.symbol!=m_symbol || swing.timeframe!=m_timeframe ||
         swing.id=="" || swing.confirmation_candle_timestamp<=0 ||
         (swing.direction!=P75_SWING_HIGH && swing.direction!=P75_SWING_LOW) ||
         !MathIsValidNumber(swing.price) || swing.price<=0) return false;
      string id=P75M6MakeLevelId(swing); if(Find(id)>=0) return false;
      bool high=(swing.direction==P75_SWING_HIGH);
      int best=-1; double best_span=DBL_MAX;
      double tol=m_config.equal_tolerance_ticks*m_tick;
      for(int i=0;i<m_count;i++)
        {
         if(m_levels[i].state!=P75_M6_LEVEL_ACTIVE || IsHigh(m_levels[i].type)!=high) continue;
         double lo=MathMin(m_levels[i].minimum_price,swing.price);
         double hi=MathMax(m_levels[i].maximum_price,swing.price);
         double span=hi-lo;
         bool choose=(best<0 || span<best_span ||
                      (MathAbs(span-best_span)<=tol*1e-10 && StringCompare(m_levels[i].id,m_levels[best].id)<0));
         if(span<=tol+tol*1e-10 && choose)
           { best=i; best_span=span; }
        }
      if(best>=0)
        {
         P75LiquidityLevel prior=m_levels[best];
         m_levels[best].minimum_price=MathMin(prior.minimum_price,swing.price);
         m_levels[best].maximum_price=MathMax(prior.maximum_price,swing.price);
         m_levels[best].member_count++;
         m_levels[best].member_ids=prior.member_ids+";"+swing.id;
         if(swing.confirmation_candle_timestamp>prior.known_at)
            m_levels[best].known_at=swing.confirmation_candle_timestamp;
         m_levels[best].type=(m_levels[best].member_count>=m_config.minimum_cluster_members ?
                              (high ? P75_M6_EQH : P75_M6_EQL) : (high ? P75_M6_BSL : P75_M6_SSL));
         m_levels[best].boundary=(high ? m_levels[best].maximum_price : m_levels[best].minimum_price);
         Emit(events,P75_M6_EVENT_LEVEL_CLUSTERED,m_levels[best],swing.confirmation_candle_timestamp,
              swing.price,0,prior.state); return true;
        }
      if(!EnsureCapacity()) { EmitCapacity(events,swing.id,swing.confirmation_candle_timestamp); return false; }
      P75LiquidityLevel l; ZeroMemory(l); l.id=id; l.symbol=m_symbol; l.timeframe=m_timeframe;
      l.type=(high ? P75_M6_BSL : P75_M6_SSL); l.state=P75_M6_LEVEL_ACTIVE;
      l.boundary=swing.price; l.minimum_price=swing.price; l.maximum_price=swing.price;
      l.member_count=1; l.member_ids=swing.id; l.known_at=swing.confirmation_candle_timestamp;
      m_levels[m_count++]=l; Emit(events,P75_M6_EVENT_LEVEL_ADDED,l,l.known_at,l.boundary,0,l.state);
      return true;
     }

   void Process(const P75Candle &candle,P75M6Event &events[])
     {
      if(!candle.valid || candle.symbol!=m_symbol || candle.timeframe!=m_timeframe) return;
      for(int i=0;i<m_count;i++)
        {
         P75LiquidityLevel l=m_levels[i]; if(l.state!=P75_M6_LEVEL_ACTIVE && l.state!=P75_M6_LEVEL_SWEEP_PENDING) continue;
         if(candle.timestamp<=l.known_at) continue;
         bool upper=IsHigh(l.type); double boundary=l.boundary;
         if(l.state==P75_M6_LEVEL_ACTIVE)
           {
            bool penetrated=(upper ? candle.high>=boundary+m_config.minimum_sweep_penetration_ticks*m_tick-m_tick*1e-10 :
                                      candle.low<=boundary-m_config.minimum_sweep_penetration_ticks*m_tick+m_tick*1e-10);
            if(!penetrated) continue;
            double penetration=(upper ? (candle.high-boundary)/m_tick : (boundary-candle.low)/m_tick);
            bool reclaimed=(upper ? candle.close<boundary-m_tick*0.5 : candle.close>boundary+m_tick*0.5);
            P75M6LevelState prior=l.state; l.pending_at=candle.timestamp; l.pending_extreme=(upper ? candle.high : candle.low);
            l.pending_age=0;
            if(reclaimed) { l.state=P75_M6_LEVEL_SWEPT; l.swept_at=candle.timestamp; l.terminal_at=candle.timestamp; }
            else if(m_config.reclaim_window_bars==0)
              {
               l.state=(upper ? (candle.close>boundary+m_tick*0.5) : (candle.close<boundary-m_tick*0.5)) ? P75_M6_LEVEL_BROKEN : P75_M6_LEVEL_ACTIVE;
               l.terminal_at=(l.state==P75_M6_LEVEL_BROKEN ? candle.timestamp : 0);
              }
            else l.state=P75_M6_LEVEL_SWEEP_PENDING;
            m_levels[i]=l; Emit(events,(reclaimed ? P75_M6_EVENT_SWEEP_CONFIRMED :
                                       (l.state==P75_M6_LEVEL_BROKEN ? P75_M6_EVENT_LEVEL_BROKEN :
                                        (m_config.reclaim_window_bars==0 ? P75_M6_EVENT_SWEEP_CANCELLED : P75_M6_EVENT_SWEEP_CANDIDATE))),
                                l,candle.timestamp,l.pending_extreme,penetration,prior);
           }
         else
           {
            bool reclaimed=(upper ? candle.close<boundary-m_tick*0.5 : candle.close>boundary+m_tick*0.5);
            l.pending_age++;
            P75M6LevelState prior=l.state;
            if(reclaimed) { l.state=P75_M6_LEVEL_SWEPT; l.swept_at=candle.timestamp; l.terminal_at=candle.timestamp; }
            else if(l.pending_age>=m_config.reclaim_window_bars)
              {
               bool remains_beyond=(upper ? candle.close>boundary+m_tick*0.5 : candle.close<boundary-m_tick*0.5);
               l.state=(remains_beyond ? P75_M6_LEVEL_BROKEN : P75_M6_LEVEL_ACTIVE);
               l.terminal_at=(remains_beyond ? candle.timestamp : 0);
              }
            m_levels[i]=l;
            if(reclaimed) Emit(events,P75_M6_EVENT_SWEEP_CONFIRMED,l,candle.timestamp,candle.close,0,prior);
            else if(l.state==P75_M6_LEVEL_BROKEN) Emit(events,P75_M6_EVENT_LEVEL_BROKEN,l,candle.timestamp,candle.close,0,prior);
            else if(l.state==P75_M6_LEVEL_ACTIVE) Emit(events,P75_M6_EVENT_SWEEP_CANCELLED,l,candle.timestamp,candle.close,0,prior);
           }
        }
     }

   void MarkGap(const datetime at,P75M6Event &events[])
     {
      for(int i=0;i<m_count;i++)
         if(m_levels[i].state==P75_M6_LEVEL_ACTIVE || m_levels[i].state==P75_M6_LEVEL_SWEEP_PENDING)
           { P75M6LevelState prior=m_levels[i].state; m_levels[i].state=P75_M6_LEVEL_UNAVAILABLE; m_levels[i].terminal_at=at; Emit(events,P75_M6_EVENT_LEVEL_UNAVAILABLE,m_levels[i],at,0,0,prior); }
     }
  };

#endif
