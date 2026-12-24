#ifndef PULSE75_SWING_DETECTOR_MQH
#define PULSE75_SWING_DETECTOR_MQH
#include "StructureTypes.mqh"

bool P75DetectTwoByTwoPivot(P75Candle &window[],const int count,
                            const double tolerance,bool &has_high,
                            bool &has_low,bool &ambiguous)
  {
   has_high=false; has_low=false; ambiguous=false;
   if(count!=5 || ArraySize(window)<5 || !MathIsValidNumber(tolerance) || tolerance<0)
      return false;
   string symbol=window[0].symbol;
   ENUM_TIMEFRAMES timeframe=window[0].timeframe;
   for(int i=0;i<5;i++)
     {
      if(!window[i].valid || window[i].symbol!=symbol || window[i].timeframe!=timeframe)
         return false;
      if(i>0 && window[i].timestamp<=window[i-1].timestamp)
         return false;
     }
   P75Candle center=window[2];
   has_high=true; has_low=true;
   for(int i=0;i<5;i++)
     {
      if(i==2) continue;
      if(center.high-window[i].high<=tolerance) has_high=false;
      if(window[i].low-center.low<=tolerance) has_low=false;
     }
   if(has_high && has_low)
     { has_high=false; has_low=false; ambiguous=true; }
   return true;
  }

class CSwingDetector
  {
private:
   P75Candle m_window[5];
   int m_count;
   datetime m_last_timestamp;

public:
   CSwingDetector()
     { m_count=0; m_last_timestamp=0; }

   void Reset()
     { m_count=0; m_last_timestamp=0; }

   datetime LastTimestamp() const { return m_last_timestamp; }
   int WindowCount() const { return m_count; }

   P75PivotStatus AddClosedCandle(const P75Candle &candle,const double tolerance,
                                  P75Swing &candidate)
     {
      if(!candle.valid || candle.timestamp<=0 || !MathIsValidNumber(tolerance) || tolerance<0)
         return P75_PIVOT_ERROR;
      if(m_last_timestamp>0 && candle.timestamp<=m_last_timestamp)
         return P75_PIVOT_ERROR;
      if(m_count<5)
         m_count++;
      else
         for(int i=1;i<5;i++) m_window[i-1]=m_window[i];
      m_window[m_count-1]=candle;
      m_last_timestamp=candle.timestamp;
      if(m_count<5) return P75_PIVOT_NONE;

      bool high=false,low=false,ambiguous=false;
      if(!P75DetectTwoByTwoPivot(m_window,5,tolerance,high,low,ambiguous))
         return P75_PIVOT_ERROR;
      if(ambiguous) return P75_PIVOT_AMBIGUOUS;
      if(!high && !low) return P75_PIVOT_NONE;
      ZeroMemory(candidate);
      candidate.symbol=candle.symbol;
      candidate.timeframe=candle.timeframe;
      candidate.price=(high ? m_window[2].high : m_window[2].low);
      candidate.pivot_timestamp=m_window[2].timestamp;
      candidate.confirmation_candle_timestamp=m_window[4].timestamp;
      candidate.direction=(high ? P75_SWING_HIGH : P75_SWING_LOW);
      candidate.classification=P75_SWING_UNCLASSIFIED;
      candidate.left_strength=2; candidate.right_strength=2;
      candidate.valid=true;
      return (high ? P75_PIVOT_HIGH : P75_PIVOT_LOW);
     }
  };

#endif
