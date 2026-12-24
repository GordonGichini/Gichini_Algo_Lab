#ifndef PULSE75_STRUCTURE_TYPES_MQH
#define PULSE75_STRUCTURE_TYPES_MQH
#include "MarketData.mqh"

enum P75SwingDirection { P75_SWING_LOW=-1, P75_SWING_HIGH=1 };
enum P75SwingClass
  {
   P75_SWING_UNCLASSIFIED=0,
   P75_SWING_HH,
   P75_SWING_HL,
   P75_SWING_LH,
   P75_SWING_LL,
   P75_SWING_EQUAL_HIGH,
   P75_SWING_EQUAL_LOW
  };
enum P75StructureBias { P75_BIAS_UNKNOWN=0, P75_BIAS_BULLISH=1, P75_BIAS_BEARISH=-1 };
enum P75StructureEventType
  {
   P75_EVENT_NONE=-1,
   P75_EVENT_SWING_CONFIRMED=0,
   P75_EVENT_BIAS_CHANGED,
   P75_EVENT_BULLISH_BOS,
   P75_EVENT_BEARISH_BOS,
   P75_EVENT_BULLISH_CHOCH,
   P75_EVENT_BEARISH_CHOCH
  };
enum P75StructureReason
  {
   P75_STRUCTURE_REASON_NONE=0,
   P75_STRUCTURE_REASON_CONFIRMED_2X2_PIVOT,
   P75_STRUCTURE_REASON_CLOSE_CROSSED_REFERENCE,
   P75_STRUCTURE_REASON_PROTECTED_SWING_BROKEN,
   P75_STRUCTURE_REASON_OPPOSITE_SWING_PAIR_CONFIRMED,
   P75_STRUCTURE_REASON_DUPLICATE_OR_OUT_OF_ORDER,
   P75_STRUCTURE_REASON_INVALID_CANDLE,
   P75_STRUCTURE_REASON_AMBIGUOUS_DUAL_PIVOT
  };

enum P75PivotStatus
  {
   P75_PIVOT_ERROR=-1,
   P75_PIVOT_NONE=0,
   P75_PIVOT_HIGH=1,
   P75_PIVOT_LOW=2,
   P75_PIVOT_AMBIGUOUS=3
  };

struct P75Swing
  {
   string id;
   string symbol;
   ENUM_TIMEFRAMES timeframe;
   double price;
   datetime pivot_timestamp;
   datetime confirmation_candle_timestamp;
   P75SwingDirection direction;
   P75SwingClass classification;
   int left_strength;
   int right_strength;
   bool valid;
   bool broken;
   bool protected_swing;
   bool invalidated;
  };

struct P75StructureEvent
  {
   string event_id;
   P75StructureEventType event_type;
   P75StructureReason reason_code;
   string symbol;
   ENUM_TIMEFRAMES timeframe;
   string swing_id;
   datetime pivot_timestamp;
   datetime swing_confirmation_timestamp;
   datetime break_candle_timestamp;
   datetime confirmation_timestamp;
   double break_price;
   P75SwingDirection direction;
   P75StructureBias prior_state;
   P75StructureBias new_state;
   P75SwingClass swing_class;
  };

struct P75StructureSnapshot
  {
   string symbol;
   ENUM_TIMEFRAMES timeframe;
   P75StructureBias bias;
   datetime last_closed_timestamp;
   int retained_swings;
   string latest_high_id;
   string latest_low_id;
   string protected_swing_id;
   bool transition_pending;
  };

string P75SwingClassName(const P75SwingClass value)
  {
   switch(value)
     {
      case P75_SWING_UNCLASSIFIED: return "UNCLASSIFIED";
      case P75_SWING_HH: return "HH";
      case P75_SWING_HL: return "HL";
      case P75_SWING_LH: return "LH";
      case P75_SWING_LL: return "LL";
      case P75_SWING_EQUAL_HIGH: return "EQUAL_HIGH";
      case P75_SWING_EQUAL_LOW: return "EQUAL_LOW";
     }
   return "UNCLASSIFIED";
  }

string P75StructureBiasName(const P75StructureBias value)
  {
   if(value==P75_BIAS_BULLISH) return "BULLISH";
   if(value==P75_BIAS_BEARISH) return "BEARISH";
   return "UNKNOWN";
  }

string P75StructureEventName(const P75StructureEventType value)
  {
   switch(value)
     {
      case P75_EVENT_SWING_CONFIRMED: return "SWING_CONFIRMED";
      case P75_EVENT_BIAS_CHANGED: return "BIAS_CHANGED";
      case P75_EVENT_BULLISH_BOS: return "BULLISH_BOS";
      case P75_EVENT_BEARISH_BOS: return "BEARISH_BOS";
      case P75_EVENT_BULLISH_CHOCH: return "BULLISH_CHOCH";
      case P75_EVENT_BEARISH_CHOCH: return "BEARISH_CHOCH";
     }
   return "UNKNOWN_EVENT";
  }

string P75StructureReasonName(const P75StructureReason value)
  {
   switch(value)
     {
      case P75_STRUCTURE_REASON_NONE: return "NONE";
      case P75_STRUCTURE_REASON_CONFIRMED_2X2_PIVOT: return "CONFIRMED_2X2_PIVOT";
      case P75_STRUCTURE_REASON_CLOSE_CROSSED_REFERENCE: return "CLOSE_CROSSED_REFERENCE";
      case P75_STRUCTURE_REASON_PROTECTED_SWING_BROKEN: return "PROTECTED_SWING_BROKEN";
      case P75_STRUCTURE_REASON_OPPOSITE_SWING_PAIR_CONFIRMED: return "OPPOSITE_SWING_PAIR_CONFIRMED";
      case P75_STRUCTURE_REASON_DUPLICATE_OR_OUT_OF_ORDER: return "DUPLICATE_OR_OUT_OF_ORDER";
      case P75_STRUCTURE_REASON_INVALID_CANDLE: return "INVALID_CANDLE";
      case P75_STRUCTURE_REASON_AMBIGUOUS_DUAL_PIVOT: return "AMBIGUOUS_DUAL_PIVOT";
     }
   return "UNKNOWN_REASON";
  }

string P75MakeSwingId(const string symbol,const ENUM_TIMEFRAMES timeframe,
                      const datetime pivot_timestamp,const P75SwingDirection direction)
  {
   string side=(direction==P75_SWING_HIGH ? "H" : "L");
   return StringFormat("%s|%s|%I64d|%s",symbol,EnumToString(timeframe),(long)pivot_timestamp,side);
  }

P75SwingClass P75ClassifyPivot(const P75SwingDirection direction,const double price,
                               const double previous_price,const bool has_previous,
                               const double tolerance)
  {
   if(!has_previous || !MathIsValidNumber(price) || !MathIsValidNumber(previous_price) ||
      !MathIsValidNumber(tolerance) || tolerance<0.0)
      return P75_SWING_UNCLASSIFIED;
   double delta=price-previous_price;
   if(MathAbs(delta)<=tolerance)
      return (direction==P75_SWING_HIGH ? P75_SWING_EQUAL_HIGH : P75_SWING_EQUAL_LOW);
   if(direction==P75_SWING_HIGH)
      return (delta>0.0 ? P75_SWING_HH : P75_SWING_LH);
   return (delta>0.0 ? P75_SWING_HL : P75_SWING_LL);
  }

P75StructureEventType P75ClassifyBreak(const P75StructureBias bias,
                                       const P75SwingDirection level_direction,
                                       const bool is_protected,
                                       const bool already_broken,
                                       const double close_price,
                                       const double level_price,
                                       const double tolerance)
  {
   if(already_broken || !MathIsValidNumber(close_price) || !MathIsValidNumber(level_price) ||
      !MathIsValidNumber(tolerance) || tolerance<0.0)
      return P75_EVENT_NONE;
   if(bias==P75_BIAS_BULLISH)
     {
      if(level_direction==P75_SWING_LOW && is_protected && close_price<level_price-tolerance)
         return P75_EVENT_BEARISH_CHOCH;
      if(level_direction==P75_SWING_HIGH && !is_protected && close_price>level_price+tolerance)
         return P75_EVENT_BULLISH_BOS;
     }
   if(bias==P75_BIAS_BEARISH)
     {
      if(level_direction==P75_SWING_HIGH && is_protected && close_price>level_price+tolerance)
         return P75_EVENT_BULLISH_CHOCH;
      if(level_direction==P75_SWING_LOW && !is_protected && close_price<level_price-tolerance)
         return P75_EVENT_BEARISH_BOS;
     }
   return P75_EVENT_NONE;
  }

#endif
