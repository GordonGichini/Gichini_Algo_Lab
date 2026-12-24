#ifndef PULSE75_MARKET_STRUCTURE_MQH
#define PULSE75_MARKET_STRUCTURE_MQH
#include "SwingDetector.mqh"

#define P75_STRUCTURE_SWING_CAPACITY 128

void P75AppendStructureEvent(P75StructureEvent &events[],const bool publish,
                             const P75StructureEvent &event)
  {
   if(!publish) return;
   int size=ArraySize(events);
   if(ArrayResize(events,size+1)!=size+1) return;
   events[size]=event;
  }

class CMarketStructureSeries
  {
private:
   string m_symbol;
   ENUM_TIMEFRAMES m_timeframe;
   double m_tolerance;
   CSwingDetector m_detector;
   P75Swing m_swings[P75_STRUCTURE_SWING_CAPACITY];
   int m_swing_count;
   P75StructureBias m_bias;
   bool m_transition_pending;
   P75StructureBias m_transition_target;
   datetime m_last_processed;

   int LatestSwingIndex(const P75SwingDirection direction) const
     {
      for(int i=m_swing_count-1;i>=0;i--)
         if(m_swings[i].valid && m_swings[i].direction==direction)
            return i;
      return -1;
     }

   int LatestClassIndex(const P75SwingDirection direction,const P75SwingClass swing_class) const
     {
      for(int i=m_swing_count-1;i>=0;i--)
         if(m_swings[i].valid && m_swings[i].direction==direction &&
            m_swings[i].classification==swing_class)
            return i;
      return -1;
     }

   int FindSwing(const string id) const
     {
      if(id=="") return -1;
      for(int i=0;i<m_swing_count;i++)
         if(m_swings[i].id==id) return i;
      return -1;
     }

   void AppendSwing(const P75Swing &swing)
     {
      if(m_swing_count>=P75_STRUCTURE_SWING_CAPACITY)
        {
         for(int i=1;i<P75_STRUCTURE_SWING_CAPACITY;i++) m_swings[i-1]=m_swings[i];
         m_swing_count=P75_STRUCTURE_SWING_CAPACITY-1;
        }
      m_swings[m_swing_count]=swing;
      m_swing_count++;
     }

   void ClassifySwing(P75Swing &swing)
     {
      int previous=LatestSwingIndex(swing.direction);
      swing.classification=P75ClassifyPivot(swing.direction,swing.price,
                                            (previous<0 ? 0.0 : m_swings[previous].price),
                                            previous>=0,m_tolerance);
     }

   P75StructureBias ComputeBias() const
     {
      int high_index=LatestSwingIndex(P75_SWING_HIGH);
      int low_index=LatestSwingIndex(P75_SWING_LOW);
      if(high_index<0 || low_index<0) return P75_BIAS_UNKNOWN;
      P75SwingClass high_class=m_swings[high_index].classification;
      P75SwingClass low_class=m_swings[low_index].classification;
      if(m_transition_pending)
        {
         if(m_transition_target==P75_BIAS_BEARISH && high_class==P75_SWING_LH && low_class==P75_SWING_LL)
            return P75_BIAS_BEARISH;
         if(m_transition_target==P75_BIAS_BULLISH && high_class==P75_SWING_HH && low_class==P75_SWING_HL)
            return P75_BIAS_BULLISH;
         return P75_BIAS_UNKNOWN;
        }
      if(high_class==P75_SWING_HH && low_class==P75_SWING_HL) return P75_BIAS_BULLISH;
      if(high_class==P75_SWING_LH && low_class==P75_SWING_LL) return P75_BIAS_BEARISH;
      return P75_BIAS_UNKNOWN;
     }

   void RefreshProtectedSwing()
     {
      for(int i=0;i<m_swing_count;i++) m_swings[i].protected_swing=false;
      if(m_bias==P75_BIAS_BULLISH)
        {
         int index=LatestClassIndex(P75_SWING_LOW,P75_SWING_HL);
         if(index>=0 && !m_swings[index].broken && !m_swings[index].invalidated)
            m_swings[index].protected_swing=true;
        }
      else if(m_bias==P75_BIAS_BEARISH)
        {
         int index=LatestClassIndex(P75_SWING_HIGH,P75_SWING_LH);
         if(index>=0 && !m_swings[index].broken && !m_swings[index].invalidated)
            m_swings[index].protected_swing=true;
        }
     }

   void FillEvent(P75StructureEvent &event,const P75StructureEventType event_type,
                  const P75StructureReason reason,const P75Swing &swing,
                  const datetime event_timestamp,const double break_price,
                  const P75StructureBias prior,const P75StructureBias next)
     {
      ZeroMemory(event);
      event.event_type=event_type; event.reason_code=reason;
      event.symbol=m_symbol; event.timeframe=m_timeframe;
      event.swing_id=swing.id; event.pivot_timestamp=swing.pivot_timestamp;
      event.swing_confirmation_timestamp=swing.confirmation_candle_timestamp;
      event.break_candle_timestamp=(event_type==P75_EVENT_SWING_CONFIRMED || event_type==P75_EVENT_BIAS_CHANGED ? 0 : event_timestamp);
      event.confirmation_timestamp=event_timestamp; event.break_price=break_price;
      event.direction=swing.direction; event.prior_state=prior; event.new_state=next;
      event.swing_class=swing.classification;
      event.event_id=StringFormat("%s|%s|%I64d",P75StructureEventName(event_type),swing.id,(long)event_timestamp);
     }

   void EvaluateBreak(const P75Candle &candle,const bool publish,
                      P75StructureEvent &events[])
     {
      if(m_bias!=P75_BIAS_BULLISH && m_bias!=P75_BIAS_BEARISH) return;
      int protected_index=-1;
      for(int i=m_swing_count-1;i>=0;i--)
         if(m_swings[i].protected_swing && m_swings[i].valid && !m_swings[i].broken)
           { protected_index=i; break; }
      if(protected_index>=0)
        {
         P75StructureEventType break_type=P75ClassifyBreak(m_bias,m_swings[protected_index].direction,
                                                           true,m_swings[protected_index].broken,
                                                           candle.close,m_swings[protected_index].price,m_tolerance);
         if(break_type==P75_EVENT_BEARISH_CHOCH || break_type==P75_EVENT_BULLISH_CHOCH)
           {
            P75StructureBias prior=m_bias;
            P75StructureBias target=(m_bias==P75_BIAS_BULLISH ? P75_BIAS_BEARISH : P75_BIAS_BULLISH);
            m_swings[protected_index].broken=true;
            m_swings[protected_index].invalidated=true;
            m_swings[protected_index].protected_swing=false;
            m_transition_pending=true; m_transition_target=target;
            m_bias=P75_BIAS_UNKNOWN;
            P75StructureEventType type=break_type;
            P75StructureEvent event;
            FillEvent(event,type,P75_STRUCTURE_REASON_PROTECTED_SWING_BROKEN,
                      m_swings[protected_index],candle.timestamp,candle.close,prior,m_bias);
            P75AppendStructureEvent(events,publish,event);
            FillEvent(event,P75_EVENT_BIAS_CHANGED,P75_STRUCTURE_REASON_PROTECTED_SWING_BROKEN,
                      m_swings[protected_index],candle.timestamp,candle.close,prior,m_bias);
            P75AppendStructureEvent(events,publish,event);
            return;
           }
        }

      P75SwingDirection ref_direction=(m_bias==P75_BIAS_BULLISH ? P75_SWING_HIGH : P75_SWING_LOW);
      P75SwingClass ref_class=(m_bias==P75_BIAS_BULLISH ? P75_SWING_HH : P75_SWING_LL);
      int reference=-1;
      for(int i=m_swing_count-1;i>=0;i--)
         if(m_swings[i].valid && !m_swings[i].invalidated &&
            m_swings[i].direction==ref_direction && m_swings[i].classification==ref_class)
           { reference=i; break; }
      if(reference<0) return;
      P75StructureEventType break_type=P75ClassifyBreak(m_bias,m_swings[reference].direction,
                                                        m_swings[reference].protected_swing,
                                                        m_swings[reference].broken,candle.close,
                                                        m_swings[reference].price,m_tolerance);
      if(break_type!=P75_EVENT_BULLISH_BOS && break_type!=P75_EVENT_BEARISH_BOS) return;
      P75StructureBias state=m_bias;
      m_swings[reference].broken=true;
      P75StructureEvent event;
      FillEvent(event,break_type,P75_STRUCTURE_REASON_CLOSE_CROSSED_REFERENCE,
                m_swings[reference],candle.timestamp,candle.close,state,state);
      P75AppendStructureEvent(events,publish,event);
     }

public:
   CMarketStructureSeries()
     {
      m_symbol=""; m_timeframe=PERIOD_CURRENT; m_tolerance=0.0;
      m_swing_count=0; m_bias=P75_BIAS_UNKNOWN;
      m_transition_pending=false; m_transition_target=P75_BIAS_UNKNOWN;
      m_last_processed=0;
     }

   void Initialize(const string symbol,const ENUM_TIMEFRAMES timeframe,const double tick_size)
     {
      m_symbol=symbol; m_timeframe=timeframe; m_tolerance=tick_size*0.5;
      m_detector.Reset(); m_swing_count=0; m_bias=P75_BIAS_UNKNOWN;
      m_transition_pending=false; m_transition_target=P75_BIAS_UNKNOWN;
      m_last_processed=0;
     }

   bool Feed(const P75Candle &candle,const bool publish,P75StructureEvent &events[])
     {
      ArrayResize(events,0);
      if(!candle.valid || candle.symbol!=m_symbol || candle.timeframe!=m_timeframe)
         return false;
      if(m_last_processed>0 && candle.timestamp<=m_last_processed)
         return false;
      // Breaks are evaluated against references confirmed before this candle.
      EvaluateBreak(candle,publish,events);

      P75Swing candidate;
      P75PivotStatus pivot=m_detector.AddClosedCandle(candle,m_tolerance,candidate);
      if(pivot==P75_PIVOT_ERROR) return false;
      m_last_processed=candle.timestamp;
      if(pivot==P75_PIVOT_HIGH || pivot==P75_PIVOT_LOW)
        {
         candidate.id=P75MakeSwingId(candidate.symbol,candidate.timeframe,
                                     candidate.pivot_timestamp,candidate.direction);
         if(FindSwing(candidate.id)<0)
           {
            ClassifySwing(candidate);
            P75StructureBias prior=m_bias;
            AppendSwing(candidate);
            P75StructureBias next=ComputeBias();
            m_bias=next;
            if(m_transition_pending && next==m_transition_target)
               m_transition_pending=false;
            RefreshProtectedSwing();
            P75StructureEvent event;
            FillEvent(event,P75_EVENT_SWING_CONFIRMED,P75_STRUCTURE_REASON_CONFIRMED_2X2_PIVOT,
                      candidate,candle.timestamp,candidate.price,prior,m_bias);
            P75AppendStructureEvent(events,publish,event);
            if(prior!=m_bias)
              {
               FillEvent(event,P75_EVENT_BIAS_CHANGED,P75_STRUCTURE_REASON_OPPOSITE_SWING_PAIR_CONFIRMED,
                         candidate,candle.timestamp,candidate.price,prior,m_bias);
               P75AppendStructureEvent(events,publish,event);
              }
           }
        }
      // A rejected outside-bar dual pivot is intentionally not stored.
      return true;
     }

   P75StructureBias Bias() const { return m_bias; }
   ENUM_TIMEFRAMES Timeframe() const { return m_timeframe; }
   int SwingCount() const { return m_swing_count; }
   datetime LastProcessed() const { return m_last_processed; }
   bool TransitionPending() const { return m_transition_pending; }
   bool GetSwing(const int index,P75Swing &swing) const
     {
      if(index<0 || index>=m_swing_count) return false;
      swing=m_swings[index]; return true;
     }
   bool Snapshot(P75StructureSnapshot &snapshot) const
     {
      snapshot.symbol=m_symbol; snapshot.timeframe=m_timeframe;
      snapshot.bias=m_bias; snapshot.last_closed_timestamp=m_last_processed;
      snapshot.retained_swings=m_swing_count; snapshot.transition_pending=m_transition_pending;
      snapshot.latest_high_id=""; snapshot.latest_low_id=""; snapshot.protected_swing_id="";
      int high=LatestSwingIndex(P75_SWING_HIGH),low=LatestSwingIndex(P75_SWING_LOW);
      if(high>=0) snapshot.latest_high_id=m_swings[high].id;
      if(low>=0) snapshot.latest_low_id=m_swings[low].id;
      for(int i=0;i<m_swing_count;i++)
         if(m_swings[i].protected_swing) snapshot.protected_swing_id=m_swings[i].id;
      return true;
     }
  };

class CMarketStructureEngine
  {
private:
   string m_symbol;
   double m_tick_size;
   CMarketStructureSeries m_series[P75_TIMEFRAME_COUNT];
   bool m_initialized[P75_TIMEFRAME_COUNT];

   int FindSeries(const ENUM_TIMEFRAMES timeframe) const
     {
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
         if(m_initialized[i] && m_series[i].Timeframe()==timeframe) return i;
      return -1;
     }

public:
   CMarketStructureEngine()
     { m_symbol=""; m_tick_size=0.0; for(int i=0;i<P75_TIMEFRAME_COUNT;i++) m_initialized[i]=false; }

   bool Initialize(CMarketDataEngine &market_data)
     {
      string symbol=market_data.Symbol();
      if(symbol!=m_symbol)
        {
         m_symbol=symbol;
         for(int i=0;i<P75_TIMEFRAME_COUNT;i++) m_initialized[i]=false;
        }
      if(m_symbol=="" || !SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE,m_tick_size) || m_tick_size<=0)
         return false;
      int ready=0;
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
        {
         ENUM_TIMEFRAMES timeframe=market_data.TimeframeAt(i);
         if(!m_initialized[i] && market_data.StatusAt(i)==P75_SERIES_READY)
           {
            m_series[i].Initialize(m_symbol,timeframe,m_tick_size);
            // M2's cache includes any updates queued by the latest Poll(). Replay
            // only the prefix so those updates remain available for publication.
            int replay_count=market_data.CachedCount(i)-market_data.UpdateCount(i);
            if(replay_count<0) replay_count=0;
            bool replay_ok=true;
            for(int j=0;j<replay_count;j++)
              {
               P75Candle candle; P75StructureEvent historical_events[];
               if(!market_data.GetCached(i,j,candle) ||
                  !m_series[i].Feed(candle,false,historical_events))
                 { replay_ok=false; break; }
              }
            m_initialized[i]=replay_ok;
           }
         if(m_initialized[i]) ready++;
        }
      return (ready>0);
     }

   bool ProcessCandle(const P75Candle &candle,const bool publish,P75StructureEvent &events[])
     {
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
         if(m_initialized[i] && m_series[i].Timeframe()==candle.timeframe)
            return m_series[i].Feed(candle,publish,events);
      ArrayResize(events,0); return false;
     }

   bool Snapshot(const ENUM_TIMEFRAMES timeframe,P75StructureSnapshot &snapshot) const
     {
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
         if(m_initialized[i] && m_series[i].Timeframe()==timeframe)
            return m_series[i].Snapshot(snapshot);
      return false;
     }

   bool IsReady(const ENUM_TIMEFRAMES timeframe) const
     { return (FindSeries(timeframe)>=0); }

   int SwingCount(const ENUM_TIMEFRAMES timeframe) const
     {
      int index=FindSeries(timeframe);
      return (index<0 ? 0 : m_series[index].SwingCount());
     }

   bool GetSwing(const ENUM_TIMEFRAMES timeframe,const int index,P75Swing &swing) const
     {
      int series_index=FindSeries(timeframe);
      if(series_index<0) return false;
      return m_series[series_index].GetSwing(index,swing);
     }
  };

#endif
