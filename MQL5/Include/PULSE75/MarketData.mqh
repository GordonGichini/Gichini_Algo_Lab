#ifndef PULSE75_MARKET_DATA_MQH
#define PULSE75_MARKET_DATA_MQH

#define P75_TIMEFRAME_COUNT 5
#define P75_MARKET_DATA_CACHE_SIZE 256

enum P75SeriesStatus
  {
   P75_SERIES_UNAVAILABLE=0,
   P75_SERIES_SYNCING=1,
   P75_SERIES_EMPTY=2,
   P75_SERIES_READY=3,
   P75_SERIES_ERROR=4,
   P75_SERIES_INVALID_DATA=5,
   P75_SERIES_HISTORY_WINDOW_EXCEEDED=6
  };

struct P75Candle
  {
   string symbol;
   ENUM_TIMEFRAMES timeframe;
   datetime timestamp;
   double open;
   double high;
   double low;
   double close;
   long tick_volume;
   int spread;
   long real_volume;
   bool valid;
  };

bool P75IsValidRate(const MqlRates &rate)
  {
   if(rate.time<=0 || !MathIsValidNumber(rate.open) ||
      !MathIsValidNumber(rate.high) || !MathIsValidNumber(rate.low) ||
      !MathIsValidNumber(rate.close))
      return false;
   if(rate.open<=0 || rate.high<=0 || rate.low<=0 || rate.close<=0)
      return false;
   if(rate.high<rate.low || rate.high<rate.open || rate.high<rate.close ||
      rate.low>rate.open || rate.low>rate.close)
      return false;
   if(rate.tick_volume<0 || rate.spread<0 || rate.real_volume<0)
      return false;
   return true;
  }

bool P75RatesOrderedOldestFirst(MqlRates &rates[],const int count)
  {
   if(count<0 || count>ArraySize(rates))
      return false;
   for(int i=1;i<count;i++)
      if(rates[i].time<=rates[i-1].time)
         return false;
   return true;
  }

int P75FindRateTimestamp(MqlRates &rates[],const int count,const datetime timestamp)
  {
   if(timestamp<=0 || count<0 || count>ArraySize(rates))
      return -1;
   for(int i=0;i<count;i++)
      if(rates[i].time==timestamp)
         return i;
   return -1;
  }

bool P75IsNewClosedTimestamp(const datetime candidate,const datetime cursor)
  {
   return (candidate>0 && candidate>cursor);
  }

P75SeriesStatus P75ClassifyCopyResult(const int copied,
                                      const bool sync_properties_available,
                                      const bool synchronized,
                                      const long series_bars)
  {
   if(!sync_properties_available || !synchronized)
      return P75_SERIES_SYNCING;
   if(copied>0)
      return P75_SERIES_READY;
   if(series_bars<=1)
      return P75_SERIES_EMPTY;
   if(copied<0)
      return P75_SERIES_ERROR;
   return P75_SERIES_SYNCING;
  }

class CMarketDataEngine
  {
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_timeframes[P75_TIMEFRAME_COUNT];
   P75SeriesStatus m_status[P75_TIMEFRAME_COUNT];
   datetime        m_last_processed[P75_TIMEFRAME_COUNT];
   int             m_cache_count[P75_TIMEFRAME_COUNT];
   P75Candle       m_cache[P75_TIMEFRAME_COUNT][P75_MARKET_DATA_CACHE_SIZE];
   P75Candle       m_updates[P75_TIMEFRAME_COUNT][P75_MARKET_DATA_CACHE_SIZE];
   int             m_update_count[P75_TIMEFRAME_COUNT];
   bool            m_symbol_available;

   void ConvertRate(const MqlRates &rate,
                    const ENUM_TIMEFRAMES timeframe,
                    P75Candle &candle)
     {
      candle.symbol=m_symbol;
      candle.timeframe=timeframe;
      candle.timestamp=rate.time;
      candle.open=rate.open;
      candle.high=rate.high;
      candle.low=rate.low;
      candle.close=rate.close;
      candle.tick_volume=rate.tick_volume;
      candle.spread=rate.spread;
      candle.real_volume=rate.real_volume;
      candle.valid=P75IsValidRate(rate);
     }

   void AppendCache(const int series_index,const P75Candle &candle)
     {
      int count=m_cache_count[series_index];
      if(count>=P75_MARKET_DATA_CACHE_SIZE)
        {
         for(int i=1;i<P75_MARKET_DATA_CACHE_SIZE;i++)
            m_cache[series_index][i-1]=m_cache[series_index][i];
         count=P75_MARKET_DATA_CACHE_SIZE-1;
        }
      m_cache[series_index][count]=candle;
      m_cache_count[series_index]=count+1;
     }

   bool LoadWindow(const int series_index,MqlRates &rates[],int &copied)
     {
      ENUM_TIMEFRAMES timeframe=m_timeframes[series_index];
      ResetLastError();
      copied=CopyRates(m_symbol,timeframe,1,P75_MARKET_DATA_CACHE_SIZE,rates);
      long synchronized=0;
      long bars=0;
      bool sync_ok=SeriesInfoInteger(m_symbol,timeframe,SERIES_SYNCHRONIZED,synchronized);
      bool bars_ok=SeriesInfoInteger(m_symbol,timeframe,SERIES_BARS_COUNT,bars);
      bool series_properties_ok=(sync_ok && bars_ok);
      m_status[series_index]=P75ClassifyCopyResult(copied,series_properties_ok,
                                                   synchronized!=0,bars);
      if(copied<=0 || m_status[series_index]!=P75_SERIES_READY)
         return false;
      if(!P75RatesOrderedOldestFirst(rates,copied))
        {
         m_status[series_index]=P75_SERIES_ERROR;
         return false;
        }
      return true;
     }

   void PrimeSeries(const int series_index)
     {
      MqlRates rates[P75_MARKET_DATA_CACHE_SIZE];
      int copied=0;
      if(!LoadWindow(series_index,rates,copied))
         return;
      m_cache_count[series_index]=0;
      m_last_processed[series_index]=0;
      for(int i=0;i<copied;i++)
        {
         P75Candle candle;
         ConvertRate(rates[i],m_timeframes[series_index],candle);
         if(!candle.valid)
           {
            m_status[series_index]=P75_SERIES_INVALID_DATA;
            m_cache_count[series_index]=0;
            m_last_processed[series_index]=0;
            return;
           }
         AppendCache(series_index,candle);
        }
      m_last_processed[series_index]=rates[copied-1].time;
      m_status[series_index]=P75_SERIES_READY;
     }

   void RefreshSeries(const int series_index)
     {
      ENUM_TIMEFRAMES timeframe=m_timeframes[series_index];
      datetime newest_closed=iTime(m_symbol,timeframe,1);
      if(newest_closed==0)
        {
         long synchronized=0;
         long bars=0;
         bool sync_ok=SeriesInfoInteger(m_symbol,timeframe,SERIES_SYNCHRONIZED,synchronized);
         bool bars_ok=SeriesInfoInteger(m_symbol,timeframe,SERIES_BARS_COUNT,bars);
         m_status[series_index]=P75ClassifyCopyResult(-1,sync_ok && bars_ok,
                                                      synchronized!=0,bars);
         return;
        }
      if(m_last_processed[series_index]==0)
        {
         PrimeSeries(series_index);
         return;
        }
      if(!P75IsNewClosedTimestamp(newest_closed,m_last_processed[series_index]))
        {
         if(m_status[series_index]!=P75_SERIES_INVALID_DATA &&
            m_status[series_index]!=P75_SERIES_HISTORY_WINDOW_EXCEEDED)
            m_status[series_index]=P75_SERIES_READY;
         return;
        }

      MqlRates rates[P75_MARKET_DATA_CACHE_SIZE];
      int copied=0;
      if(!LoadWindow(series_index,rates,copied))
         return;

      int previous_index=P75FindRateTimestamp(rates,copied,m_last_processed[series_index]);
      if(previous_index<0)
        {
         m_status[series_index]=P75_SERIES_HISTORY_WINDOW_EXCEEDED;
         return;
        }

      m_update_count[series_index]=0;
      for(int i=previous_index+1;i<copied;i++)
        {
         P75Candle candle;
         ConvertRate(rates[i],timeframe,candle);
         if(!candle.valid || !P75IsNewClosedTimestamp(candle.timestamp,
                                                       m_last_processed[series_index]))
           {
            m_status[series_index]=P75_SERIES_INVALID_DATA;
            m_update_count[series_index]=0;
            return;
           }
         int update_index=m_update_count[series_index];
         if(update_index>=P75_MARKET_DATA_CACHE_SIZE)
           {
            m_status[series_index]=P75_SERIES_HISTORY_WINDOW_EXCEEDED;
            m_update_count[series_index]=0;
            return;
           }
         m_updates[series_index][update_index]=candle;
         m_update_count[series_index]++;
         AppendCache(series_index,candle);
         m_last_processed[series_index]=candle.timestamp;
        }
      m_status[series_index]=P75_SERIES_READY;
     }

public:
   CMarketDataEngine()
     {
      m_symbol="";
      m_timeframes[0]=PERIOD_W1;
      m_timeframes[1]=PERIOD_D1;
      m_timeframes[2]=PERIOD_H4;
      m_timeframes[3]=PERIOD_H1;
      m_timeframes[4]=PERIOD_M15;
      m_symbol_available=false;
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
        {
         m_status[i]=P75_SERIES_UNAVAILABLE;
         m_last_processed[i]=0;
         m_cache_count[i]=0;
         m_update_count[i]=0;
        }
     }

   bool Initialize(const string symbol)
     {
      m_symbol=symbol;
      m_symbol_available=SymbolSelect(m_symbol,true);
      if(!m_symbol_available)
        {
         for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
            m_status[i]=P75_SERIES_UNAVAILABLE;
         return false;
        }
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
         PrimeSeries(i);
      return true;
     }

   void Poll()
     {
      if(!m_symbol_available)
        {
         m_symbol_available=SymbolSelect(m_symbol,true);
         if(!m_symbol_available)
            return;
         for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
            PrimeSeries(i);
         return;
        }
      for(int i=0;i<P75_TIMEFRAME_COUNT;i++)
        {
         m_update_count[i]=0;
         RefreshSeries(i);
        }
     }

   int TimeframeCount() const { return P75_TIMEFRAME_COUNT; }
   ENUM_TIMEFRAMES TimeframeAt(const int index) const
     { return (index>=0 && index<P75_TIMEFRAME_COUNT) ? m_timeframes[index] : PERIOD_CURRENT; }
   P75SeriesStatus StatusAt(const int index) const
     { return (index>=0 && index<P75_TIMEFRAME_COUNT) ? m_status[index] : P75_SERIES_UNAVAILABLE; }
   string StatusName(const int index) const
     {
      if(index<0 || index>=P75_TIMEFRAME_COUNT)
         return "UNAVAILABLE";
      switch(m_status[index])
        {
         case P75_SERIES_UNAVAILABLE: return "UNAVAILABLE";
         case P75_SERIES_SYNCING: return "SYNCING";
         case P75_SERIES_EMPTY: return "EMPTY";
         case P75_SERIES_READY: return "READY";
         case P75_SERIES_ERROR: return "ERROR";
         case P75_SERIES_INVALID_DATA: return "INVALID_DATA";
         case P75_SERIES_HISTORY_WINDOW_EXCEEDED: return "HISTORY_WINDOW_EXCEEDED";
        }
      return "ERROR";
     }
   string Symbol() const { return m_symbol; }
   int CachedCount(const int index) const
     { return (index>=0 && index<P75_TIMEFRAME_COUNT) ? m_cache_count[index] : 0; }
   datetime LastProcessed(const int index) const
     { return (index>=0 && index<P75_TIMEFRAME_COUNT) ? m_last_processed[index] : 0; }
   int UpdateCount(const int index) const
     { return (index>=0 && index<P75_TIMEFRAME_COUNT) ? m_update_count[index] : 0; }
   bool GetCached(const int series_index,const int candle_index,P75Candle &candle) const
     {
      if(series_index<0 || series_index>=P75_TIMEFRAME_COUNT ||
         candle_index<0 || candle_index>=m_cache_count[series_index])
         return false;
      candle=m_cache[series_index][candle_index];
      return true;
     }
   bool GetUpdate(const int series_index,const int update_index,P75Candle &candle) const
     {
      if(series_index<0 || series_index>=P75_TIMEFRAME_COUNT ||
         update_index<0 || update_index>=m_update_count[series_index])
         return false;
      candle=m_updates[series_index][update_index];
      return true;
     }
  };

#endif
