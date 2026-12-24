#ifndef PULSE75_AMD_STATE_MACHINE_MQH
#define PULSE75_AMD_STATE_MACHINE_MQH

#include "AMDRangeDetector.mqh"

#define P75_AMD_SWING_CAPACITY 128
#define P75_AMD_CANDLE_CAPACITY P75_MARKET_DATA_CACHE_SIZE

void P75AppendAMDEvent(P75AMDEvent &events[],const bool publish,const P75AMDEvent &event)
  {
   if(!publish) return;
   int size=ArraySize(events);
   if(ArrayResize(events,size+1)==size+1) events[size]=event;
  }

class CAMDStateMachine
  {
private:
   string m_symbol;
   ENUM_TIMEFRAMES m_timeframe;
   double m_tick_size;
   bool m_initialized;
   bool m_seed_only;
   datetime m_last_processed;
   datetime m_terminal_timestamp;
   int m_next_ordinal;
   int m_swing_count;
   int m_candle_count;
   P75Swing m_swings[P75_AMD_SWING_CAPACITY];
   P75Candle m_candles[P75_AMD_CANDLE_CAPACITY];
   P75AMDSequence m_sequence;

   void AppendCandle(const P75Candle &candle)
     {
      if(m_candle_count>=P75_AMD_CANDLE_CAPACITY)
        {
         for(int i=1;i<P75_AMD_CANDLE_CAPACITY;i++) m_candles[i-1]=m_candles[i];
         m_candle_count=P75_AMD_CANDLE_CAPACITY-1;
        }
      m_candles[m_candle_count]=candle;
      m_candle_count++;
     }

   void AppendSwing(const P75Swing &swing)
     {
      for(int i=0;i<m_swing_count;i++)
         if(m_swings[i].id==swing.id) return;
      if(m_swing_count>=P75_AMD_SWING_CAPACITY)
        {
         for(int i=1;i<P75_AMD_SWING_CAPACITY;i++) m_swings[i-1]=m_swings[i];
         m_swing_count=P75_AMD_SWING_CAPACITY-1;
        }
      m_swings[m_swing_count]=swing;
      m_swing_count++;
     }

   void AddStructureEvents(P75StructureEvent &structure_events[],const int count,
                           const datetime through)
     {
      int limit=count;
      if(limit>ArraySize(structure_events)) limit=ArraySize(structure_events);
      if(limit<0) limit=0;
      for(int i=0;i<limit;i++)
        {
         P75StructureEvent event=structure_events[i];
         if(event.timeframe!=m_timeframe || event.symbol!=m_symbol) continue;
         if(event.event_type!=P75_EVENT_SWING_CONFIRMED || event.swing_id=="" ||
            event.swing_confirmation_timestamp<=0 || event.pivot_timestamp<=0 ||
            event.swing_confirmation_timestamp>through || event.break_price<=0.0)
            continue;
         P75Swing swing;
         ZeroMemory(swing);
         swing.id=event.swing_id; swing.symbol=event.symbol; swing.timeframe=event.timeframe;
         swing.price=event.break_price; swing.pivot_timestamp=event.pivot_timestamp;
         swing.confirmation_candle_timestamp=event.swing_confirmation_timestamp;
         swing.direction=event.direction; swing.classification=event.swing_class;
         swing.left_strength=2; swing.right_strength=2; swing.valid=true;
         AppendSwing(swing);
        }
     }

   void AddHistoricalSwing(const P75Swing &swing)
     { AppendSwing(swing); }

   void BuildEvent(P75AMDEvent &event,const P75AMDState previous,
                   const P75AMDReason reason,const datetime timestamp,
                   const double price,const string m4_event_id="",
                   const string m4_swing_id="") const
     {
      ZeroMemory(event);
      event.sequence_id=m_sequence.id; event.symbol=m_symbol;
      event.timeframe=m_timeframe; event.previous_state=previous;
      event.state=m_sequence.state; event.direction=m_sequence.direction;
      event.reason_code=reason; event.transition_timestamp=timestamp;
      event.pivot_timestamp=m_sequence.range_start_timestamp;
      event.pivot_confirmation_timestamp=m_sequence.range_confirmation_timestamp;
      event.sweep_timestamp=m_sequence.sweep_timestamp;
      event.reclaim_timestamp=m_sequence.reclaim_timestamp;
      event.distribution_break_timestamp=m_sequence.distribution_break_timestamp;
      event.range_high=m_sequence.range_high; event.range_low=m_sequence.range_low;
      event.event_price=price; event.m4_event_id=m4_event_id;
      event.m4_swing_id=m4_swing_id; event.price_pattern_hypothesis=true;
      event.id=StringFormat("%s|%s|%I64d",m_sequence.id,
                            P75AMDStateName(m_sequence.state),(long)timestamp);
     }

   void Transition(const P75AMDState next,const P75AMDReason reason,
                   const datetime timestamp,const double price,const bool publish,
                   P75AMDEvent &events[],const string m4_event_id="",
                   const string m4_swing_id="")
     {
      P75AMDState previous=m_sequence.state;
      m_sequence.previous_state=previous; m_sequence.state=next;
      m_sequence.reason_code=reason;
      if(next==P75_AMD_INVALIDATED) m_sequence.invalidation_timestamp=timestamp;
      if(next==P75_AMD_EXPIRED) m_sequence.expiry_timestamp=timestamp;
      if(next==P75_AMD_INVALIDATED || next==P75_AMD_EXPIRED)
         m_terminal_timestamp=timestamp;
      P75AMDEvent event;
      BuildEvent(event,previous,reason,timestamp,price,m4_event_id,m4_swing_id);
      P75AppendAMDEvent(events,publish,event);
     }

   bool IsInside(const double close_price) const
     {
      double tolerance=m_tick_size*0.5;
      return (close_price>m_sequence.range_low+tolerance &&
              close_price<m_sequence.range_high-tolerance);
     }

   bool IsBeyondHigh(const double close_price) const
     { return close_price>m_sequence.range_high+m_tick_size*0.5; }

   bool IsBeyondLow(const double close_price) const
     { return close_price<m_sequence.range_low-m_tick_size*0.5; }

   void StartSequence(const P75AMDRange &range,const int duration,
                      const datetime confirmation,const bool volatility_available,
                      const double atr,const bool publish,P75AMDEvent &events[])
     {
      int ordinal=m_next_ordinal++;
      ZeroMemory(m_sequence);
      m_sequence.id=P75MakeAMDSequenceId(m_symbol,m_timeframe,range.start_timestamp,ordinal);
      m_sequence.symbol=m_symbol; m_sequence.timeframe=m_timeframe;
      m_sequence.state=P75_AMD_UNKNOWN; m_sequence.previous_state=P75_AMD_UNKNOWN;
      m_sequence.range_high=range.high; m_sequence.range_low=range.low;
      m_sequence.range_start_timestamp=range.start_timestamp;
      m_sequence.range_confirmation_timestamp=confirmation;
      m_sequence.range_duration_bars=duration;
      m_sequence.expiry_bars=duration; m_sequence.age_bars=0;
      m_sequence.atr14=atr; m_sequence.volatility_available=volatility_available;
      m_sequence.range_width_atr=(volatility_available ?
                                  (range.high-range.low)/atr : 0.0);
      m_sequence.swing_high_1_id=range.swing_high_1_id;
      m_sequence.swing_high_2_id=range.swing_high_2_id;
      m_sequence.swing_low_1_id=range.swing_low_1_id;
      m_sequence.swing_low_2_id=range.swing_low_2_id;
      m_sequence.price_pattern_hypothesis=true;
      Transition(P75_AMD_RANGE_CANDIDATE,P75_AMD_REASON_RANGE_SWINGS_READY,
                 confirmation,0.0,publish,events);
      Transition(P75_AMD_ACCUMULATION,P75_AMD_REASON_RANGE_CONFIRMED,
                 confirmation,0.0,publish,events);
     }

   bool LatestFourAfterTerminal() const
     {
      if(m_swing_count<4) return false;
      if(m_terminal_timestamp<=0) return true;
      for(int i=m_swing_count-4;i<m_swing_count;i++)
         if(m_swings[i].confirmation_candle_timestamp<=m_terminal_timestamp)
            return false;
      return true;
     }

   bool HasSweepAfterFourthPivot(const P75AMDRange &range,const datetime through) const
     {
      int first=-1,last=-1;
      for(int i=0;i<m_candle_count;i++)
        {
         if(m_candles[i].timestamp==range.fourth_swing_confirmation_timestamp) first=i;
         if(m_candles[i].timestamp==through) last=i;
        }
      if(first<0 || last<first) return true;
      for(int i=first;i<=last;i++)
         if(m_candles[i].high>=range.high+m_tick_size ||
            m_candles[i].low<=range.low-m_tick_size)
            return true;
      return false;
     }

   bool TryConfirmRange(const P75StructureSnapshot &snapshot,
                        const datetime through,const bool publish,
                        P75AMDEvent &events[])
     {
      if(m_sequence.state!=P75_AMD_UNKNOWN && m_sequence.state!=P75_AMD_INVALIDATED &&
         m_sequence.state!=P75_AMD_EXPIRED)
         return false;
      if(snapshot.bias!=P75_BIAS_UNKNOWN || snapshot.transition_pending ||
         !LatestFourAfterTerminal())
         return false;
      P75AMDRange range; P75AMDReason reason;
      if(!P75BuildAMDRange(m_symbol,m_timeframe,m_swings,m_swing_count,
                           m_tick_size,range,reason))
         return false;
      if(through<range.fourth_swing_confirmation_timestamp)
         return false;
      // Startup cannot reconstruct old M4 BOS events from the current snapshot.
      // Seed only an untouched range; never silently rewind a past sweep.
      if(m_seed_only && HasSweepAfterFourthPivot(range,through))
         return false;
      int duration=0;
      if(!P75AMDRangeContained(m_candles,m_candle_count,through,range,
                               m_tick_size*0.5,duration,reason))
         return false;
      double atr=0.0;
      bool atr_ready=P75ComputeAMDATR14(m_candles,m_candle_count,through,atr);
      StartSequence(range,duration,through,atr_ready,atr,publish,events);
      return true;
     }

   void RecordAlignedBOS(P75StructureEvent &structure_events[],const int count,
                         const datetime through)
     {
      if(m_sequence.state!=P75_AMD_MANIPULATION) return;
      int limit=count;
      if(limit>ArraySize(structure_events)) limit=ArraySize(structure_events);
      if(limit<0) limit=0;
      for(int i=0;i<limit;i++)
        {
         P75StructureEvent event=structure_events[i];
         if(event.symbol!=m_symbol || event.timeframe!=m_timeframe ||
            event.confirmation_timestamp>through)
            continue;
         bool direction_match=(m_sequence.direction==P75_AMD_BULLISH &&
                               event.event_type==P75_EVENT_BULLISH_BOS) ||
                              (m_sequence.direction==P75_AMD_BEARISH &&
                               event.event_type==P75_EVENT_BEARISH_BOS);
         if(direction_match && event.confirmation_timestamp>=m_sequence.reclaim_timestamp)
           {
            m_sequence.m4_bos_event_id=event.event_id;
            m_sequence.m4_bos_swing_id=event.swing_id;
            m_sequence.m4_bos_timestamp=event.confirmation_timestamp;
           }
        }
     }

   void Invalidate(const P75AMDReason reason,const P75Candle &candle,
                   const bool publish,P75AMDEvent &events[],const double price=0.0)
     {
      if(m_sequence.state==P75_AMD_UNKNOWN || m_sequence.state==P75_AMD_DISTRIBUTION ||
         m_sequence.state==P75_AMD_INVALIDATED || m_sequence.state==P75_AMD_EXPIRED)
         return;
      Transition(P75_AMD_INVALIDATED,reason,candle.timestamp,price,publish,events,
                 m_sequence.m4_bos_event_id,m_sequence.m4_bos_swing_id);
     }

   void Expire(const P75Candle &candle,const bool publish,P75AMDEvent &events[])
     {
      Transition(P75_AMD_EXPIRED,P75_AMD_REASON_SEQUENCE_EXPIRED,
                 candle.timestamp,0.0,publish,events,
                 m_sequence.m4_bos_event_id,m_sequence.m4_bos_swing_id);
     }

   void ProcessActiveState(const P75Candle &candle,
                           P75StructureEvent &structure_events[],const int structure_count,
                           const bool publish,P75AMDEvent &events[])
     {
      double tolerance=m_tick_size*0.5;
      bool inside=IsInside(candle.close);
      if(m_sequence.state==P75_AMD_ACCUMULATION)
        {
         bool upside=(candle.high>=m_sequence.range_high+m_tick_size);
         bool downside=(candle.low<=m_sequence.range_low-m_tick_size);
         if(upside && downside)
           { Invalidate(P75_AMD_REASON_AMBIGUOUS_DOUBLE_SWEEP,candle,publish,events); return; }
         if(upside || downside)
           {
            m_sequence.sweep_side=(upside ? P75_AMD_BULLISH : P75_AMD_BEARISH);
            m_sequence.direction=(upside ? P75_AMD_BEARISH : P75_AMD_BULLISH);
            m_sequence.sweep_extreme=(upside ? candle.high : candle.low);
            m_sequence.sweep_timestamp=candle.timestamp;
            Transition(P75_AMD_SWEEP_CANDIDATE,P75_AMD_REASON_SWEEP_OBSERVED,
                       candle.timestamp,m_sequence.sweep_extreme,publish,events);
            if(inside)
              {
               m_sequence.reclaim_timestamp=candle.timestamp;
               Transition(P75_AMD_MANIPULATION,P75_AMD_REASON_SWEEP_RECLAIMED,
                          candle.timestamp,candle.close,publish,events);
               RecordAlignedBOS(structure_events,structure_count,candle.timestamp);
              }
            return;
           }
         if(IsBeyondHigh(candle.close) || IsBeyondLow(candle.close))
            Invalidate(P75_AMD_REASON_BREAKOUT_WITHOUT_MANIPULATION,candle,publish,events,candle.close);
         return;
        }

      if(m_sequence.state==P75_AMD_SWEEP_CANDIDATE)
        {
         bool opposite_sweep=(m_sequence.direction==P75_AMD_BULLISH ?
                              candle.high>=m_sequence.range_high+m_tick_size :
                              candle.low<=m_sequence.range_low-m_tick_size);
         if(opposite_sweep)
           { Invalidate(P75_AMD_REASON_AMBIGUOUS_DOUBLE_SWEEP,candle,publish,events); return; }
         if(inside)
           {
            m_sequence.reclaim_timestamp=candle.timestamp;
            Transition(P75_AMD_MANIPULATION,P75_AMD_REASON_SWEEP_RECLAIMED,
                       candle.timestamp,candle.close,publish,events);
            RecordAlignedBOS(structure_events,structure_count,candle.timestamp);
           }
         else
            Invalidate(P75_AMD_REASON_SWEEP_NOT_RECLAIMED,candle,publish,events,candle.close);
         return;
        }

      if(m_sequence.state==P75_AMD_MANIPULATION)
        {
         RecordAlignedBOS(structure_events,structure_count,candle.timestamp);
         bool expected_break=(m_sequence.direction==P75_AMD_BULLISH ?
                              IsBeyondHigh(candle.close) : IsBeyondLow(candle.close));
         bool wrong_break=(m_sequence.direction==P75_AMD_BULLISH ?
                           IsBeyondLow(candle.close) : IsBeyondHigh(candle.close));
         if(wrong_break)
           { Invalidate(P75_AMD_REASON_WRONG_SIDE_BREAK,candle,publish,events,candle.close); return; }
         if(expected_break)
           {
            if(m_sequence.m4_bos_event_id=="" ||
               m_sequence.m4_bos_timestamp<m_sequence.reclaim_timestamp ||
               m_sequence.m4_bos_timestamp>candle.timestamp)
              { Invalidate(P75_AMD_REASON_M4_BOS_MISSING,candle,publish,events,candle.close); return; }
            m_sequence.distribution_break_timestamp=candle.timestamp;
            Transition(P75_AMD_DISTRIBUTION_CANDIDATE,P75_AMD_REASON_DISTRIBUTION_BREAK,
                       candle.timestamp,candle.close,publish,events,
                       m_sequence.m4_bos_event_id,m_sequence.m4_bos_swing_id);
           }
         return;
        }

      if(m_sequence.state==P75_AMD_DISTRIBUTION_CANDIDATE)
        {
         bool follow=(m_sequence.direction==P75_AMD_BULLISH ?
                      IsBeyondHigh(candle.close) : IsBeyondLow(candle.close));
         if(follow)
           {
            m_sequence.distribution_confirmation_timestamp=candle.timestamp;
            Transition(P75_AMD_DISTRIBUTION,P75_AMD_REASON_DISTRIBUTION_FOLLOW_THROUGH,
                       candle.timestamp,candle.close,publish,events,
                       m_sequence.m4_bos_event_id,m_sequence.m4_bos_swing_id);
           }
         else
            Invalidate(P75_AMD_REASON_FAILED_FOLLOW_THROUGH,candle,publish,events,candle.close);
        }
     }

public:
   CAMDStateMachine()
     {
      m_symbol=""; m_timeframe=PERIOD_CURRENT; m_tick_size=0.0;
      m_initialized=false; m_seed_only=false; m_last_processed=0; m_terminal_timestamp=0;
      m_next_ordinal=0; m_swing_count=0; m_candle_count=0;
      ZeroMemory(m_sequence);
     }

   bool InitializeStream(const string symbol,const ENUM_TIMEFRAMES timeframe,
                         const double tick_size)
     {
      if(symbol=="" || PeriodSeconds(timeframe)<=0 || tick_size<=0.0 ||
         !MathIsValidNumber(tick_size))
        { m_initialized=false; return false; }
      m_symbol=symbol; m_timeframe=timeframe; m_tick_size=tick_size;
      m_last_processed=0; m_terminal_timestamp=0; m_next_ordinal=0;
      m_swing_count=0; m_candle_count=0; m_seed_only=false;
      ZeroMemory(m_sequence);
      m_sequence.symbol=symbol; m_sequence.timeframe=timeframe;
      m_sequence.state=P75_AMD_UNKNOWN; m_sequence.previous_state=P75_AMD_UNKNOWN;
      m_initialized=true;
      return true;
     }

   bool Initialize(CMarketDataEngine &market_data,CMarketStructureEngine &structure)
     {
      string symbol=market_data.Symbol();
      if(symbol=="" || !structure.IsReady(PERIOD_H4) ||
         !SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE,m_tick_size) || m_tick_size<=0.0)
         return false;
      int slot=-1;
      for(int i=0;i<market_data.TimeframeCount();i++)
         if(market_data.TimeframeAt(i)==PERIOD_H4) { slot=i; break; }
      if(slot<0 || market_data.StatusAt(slot)!=P75_SERIES_READY ||
         market_data.CachedCount(slot)<=0)
         return false;
      m_initialized=false;
      if(!InitializeStream(symbol,PERIOD_H4,m_tick_size)) return false;

      for(int i=0;i<market_data.CachedCount(slot);i++)
        {
         P75Candle candle;
         if(!market_data.GetCached(slot,i,candle)) { m_initialized=false; return false; }
         if(i>0 && candle.timestamp<=m_candles[m_candle_count-1].timestamp)
           { m_initialized=false; return false; }
         AppendCandle(candle);
        }
      int swing_count=structure.SwingCount(m_timeframe);
      int first=swing_count-P75_AMD_SWING_CAPACITY;
      if(first<0) first=0;
      for(int j=first;j<swing_count;j++)
        {
         P75Swing swing;
         if(!structure.GetSwing(m_timeframe,j,swing)) { m_initialized=false; return false; }
         AddHistoricalSwing(swing);
        }
      P75StructureSnapshot snapshot;
      if(!structure.Snapshot(m_timeframe,snapshot) ||
         snapshot.last_closed_timestamp!=m_candles[m_candle_count-1].timestamp)
        { m_initialized=false; return false; }
      m_last_processed=snapshot.last_closed_timestamp;
      m_initialized=true;
      P75AMDEvent historical_events[];
      m_seed_only=true;
      TryConfirmRange(snapshot,m_last_processed,false,historical_events);
      m_seed_only=false;
      return true;
     }

   bool Feed(const P75Candle &candle,const P75StructureSnapshot &snapshot,
             P75StructureEvent &structure_events[],const int structure_count,
             P75AMDEvent &events[])
     {
      ArrayResize(events,0);
      if(!m_initialized || !candle.valid || candle.symbol!=m_symbol ||
         candle.timeframe!=m_timeframe || candle.timestamp<=0 ||
         snapshot.symbol!=m_symbol || snapshot.timeframe!=m_timeframe ||
         snapshot.last_closed_timestamp!=candle.timestamp)
         return false;
      if(candle.timestamp<=m_last_processed) return false;
      int period_seconds=PeriodSeconds(m_timeframe);
      if(period_seconds<=0) return false;
      bool data_gap=(m_last_processed>0 && candle.timestamp-m_last_processed!=period_seconds);
      bool had_active=(m_sequence.state==P75_AMD_ACCUMULATION ||
                       m_sequence.state==P75_AMD_SWEEP_CANDIDATE ||
                       m_sequence.state==P75_AMD_MANIPULATION ||
                       m_sequence.state==P75_AMD_DISTRIBUTION_CANDIDATE);
      AppendCandle(candle);
      m_last_processed=candle.timestamp;
      AddStructureEvents(structure_events,structure_count,candle.timestamp);
      if(data_gap)
        {
         Invalidate(P75_AMD_REASON_DATA_GAP,candle,true,events);
         return true;
        }
      if(had_active) m_sequence.age_bars++;
      if(m_sequence.state==P75_AMD_UNKNOWN || m_sequence.state==P75_AMD_INVALIDATED ||
         m_sequence.state==P75_AMD_EXPIRED)
        {
         if(TryConfirmRange(snapshot,candle.timestamp,true,events))
           {
            ProcessActiveState(candle,structure_events,structure_count,true,events);
            return true;
           }
         return true;
        }
      ProcessActiveState(candle,structure_events,structure_count,true,events);
      // Expiry is evaluated after price events so a qualifying sweep or
      // distribution on the final permitted bar is not discarded.
      if((m_sequence.state==P75_AMD_ACCUMULATION || m_sequence.state==P75_AMD_SWEEP_CANDIDATE ||
          m_sequence.state==P75_AMD_MANIPULATION || m_sequence.state==P75_AMD_DISTRIBUTION_CANDIDATE) &&
         m_sequence.age_bars>=m_sequence.expiry_bars)
        {
         // A sweep at the expiry boundary may still use its one-bar reclaim window.
         if(m_sequence.state!=P75_AMD_SWEEP_CANDIDATE)
            Expire(candle,true,events);
        }
      return true;
     }

   bool Snapshot(P75AMDSequence &sequence) const
     {
      if(!m_initialized) return false;
      sequence=m_sequence; return true;
     }

   bool Ready() const { return m_initialized; }
   datetime LastProcessed() const { return m_last_processed; }
  };

#endif
