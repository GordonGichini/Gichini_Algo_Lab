#ifndef PULSE75_AMD_TYPES_MQH
#define PULSE75_AMD_TYPES_MQH

#include "MarketStructure.mqh"

enum P75AMDState
  {
   P75_AMD_UNKNOWN=0,
   P75_AMD_RANGE_CANDIDATE,
   P75_AMD_ACCUMULATION,
   P75_AMD_SWEEP_CANDIDATE,
   P75_AMD_MANIPULATION,
   P75_AMD_DISTRIBUTION_CANDIDATE,
   P75_AMD_DISTRIBUTION,
   P75_AMD_INVALIDATED,
   P75_AMD_EXPIRED
  };

enum P75AMDDirection { P75_AMD_DIRECTION_NONE=0, P75_AMD_BULLISH=1, P75_AMD_BEARISH=-1 };

enum P75AMDReason
  {
   P75_AMD_REASON_NONE=0,
   P75_AMD_REASON_RANGE_SWINGS_READY,
   P75_AMD_REASON_RANGE_CONFIRMED,
   P75_AMD_REASON_RANGE_NOT_CONTAINED,
   P75_AMD_REASON_RANGE_TREND_CONTEXT,
   P75_AMD_REASON_SWEEP_OBSERVED,
   P75_AMD_REASON_SWEEP_RECLAIMED,
   P75_AMD_REASON_SWEEP_NOT_RECLAIMED,
   P75_AMD_REASON_AMBIGUOUS_DOUBLE_SWEEP,
   P75_AMD_REASON_BREAKOUT_WITHOUT_MANIPULATION,
   P75_AMD_REASON_DISTRIBUTION_BREAK,
   P75_AMD_REASON_DISTRIBUTION_FOLLOW_THROUGH,
   P75_AMD_REASON_FAILED_FOLLOW_THROUGH,
   P75_AMD_REASON_M4_BOS_MISSING,
   P75_AMD_REASON_WRONG_SIDE_BREAK,
   P75_AMD_REASON_SEQUENCE_EXPIRED,
   P75_AMD_REASON_DATA_GAP,
   P75_AMD_REASON_INVALID_CANDLE,
   P75_AMD_REASON_DUPLICATE_OR_OUT_OF_ORDER,
   P75_AMD_REASON_INSUFFICIENT_HISTORY
  };

struct P75AMDRange
  {
   string symbol;
   ENUM_TIMEFRAMES timeframe;
   double high;
   double low;
   datetime start_timestamp;
   datetime fourth_swing_confirmation_timestamp;
   int duration_bars;
   string swing_high_1_id;
   string swing_high_2_id;
   string swing_low_1_id;
   string swing_low_2_id;
  };

struct P75AMDSequence
  {
   string id;
   string symbol;
   ENUM_TIMEFRAMES timeframe;
   P75AMDState state;
   P75AMDState previous_state;
   P75AMDDirection direction;
   double range_high;
   double range_low;
   datetime range_start_timestamp;
   datetime range_confirmation_timestamp;
   int range_duration_bars;
   int expiry_bars;
   int age_bars;
   double atr14;
   double range_width_atr;
   bool volatility_available;
   string swing_high_1_id;
   string swing_high_2_id;
   string swing_low_1_id;
   string swing_low_2_id;
   P75AMDDirection sweep_side;
   double sweep_extreme;
   datetime sweep_timestamp;
   datetime reclaim_timestamp;
   string m4_bos_event_id;
   string m4_bos_swing_id;
   datetime m4_bos_timestamp;
   datetime distribution_break_timestamp;
   datetime distribution_confirmation_timestamp;
   datetime expiry_timestamp;
   datetime invalidation_timestamp;
   P75AMDReason reason_code;
   bool price_pattern_hypothesis;
  };

struct P75AMDEvent
  {
   string id;
   string sequence_id;
   string symbol;
   ENUM_TIMEFRAMES timeframe;
   P75AMDState previous_state;
   P75AMDState state;
   P75AMDDirection direction;
   P75AMDReason reason_code;
   datetime transition_timestamp;
   datetime pivot_timestamp;
   datetime pivot_confirmation_timestamp;
   datetime sweep_timestamp;
   datetime reclaim_timestamp;
   datetime distribution_break_timestamp;
   double range_high;
   double range_low;
   double event_price;
   string m4_swing_id;
   string m4_event_id;
   bool price_pattern_hypothesis;
  };

string P75AMDStateName(const P75AMDState state)
  {
   switch(state)
     {
      case P75_AMD_UNKNOWN: return "UNKNOWN";
      case P75_AMD_RANGE_CANDIDATE: return "RANGE_CANDIDATE";
      case P75_AMD_ACCUMULATION: return "ACCUMULATION";
      case P75_AMD_SWEEP_CANDIDATE: return "SWEEP_CANDIDATE";
      case P75_AMD_MANIPULATION: return "MANIPULATION";
      case P75_AMD_DISTRIBUTION_CANDIDATE: return "DISTRIBUTION_CANDIDATE";
      case P75_AMD_DISTRIBUTION: return "DISTRIBUTION";
      case P75_AMD_INVALIDATED: return "INVALIDATED";
      case P75_AMD_EXPIRED: return "EXPIRED";
     }
   return "UNKNOWN";
  }

string P75AMDDirectionName(const P75AMDDirection direction)
  {
   if(direction==P75_AMD_BULLISH) return "BULLISH";
   if(direction==P75_AMD_BEARISH) return "BEARISH";
   return "NONE";
  }

string P75AMDReasonName(const P75AMDReason reason)
  {
   switch(reason)
     {
      case P75_AMD_REASON_NONE: return "NONE";
      case P75_AMD_REASON_RANGE_SWINGS_READY: return "RANGE_SWINGS_READY";
      case P75_AMD_REASON_RANGE_CONFIRMED: return "RANGE_CONFIRMED";
      case P75_AMD_REASON_RANGE_NOT_CONTAINED: return "RANGE_NOT_CONTAINED";
      case P75_AMD_REASON_RANGE_TREND_CONTEXT: return "RANGE_TREND_CONTEXT";
      case P75_AMD_REASON_SWEEP_OBSERVED: return "SWEEP_OBSERVED";
      case P75_AMD_REASON_SWEEP_RECLAIMED: return "SWEEP_RECLAIMED";
      case P75_AMD_REASON_SWEEP_NOT_RECLAIMED: return "SWEEP_NOT_RECLAIMED";
      case P75_AMD_REASON_AMBIGUOUS_DOUBLE_SWEEP: return "AMBIGUOUS_DOUBLE_SWEEP";
      case P75_AMD_REASON_BREAKOUT_WITHOUT_MANIPULATION: return "BREAKOUT_WITHOUT_MANIPULATION";
      case P75_AMD_REASON_DISTRIBUTION_BREAK: return "DISTRIBUTION_BREAK";
      case P75_AMD_REASON_DISTRIBUTION_FOLLOW_THROUGH: return "DISTRIBUTION_FOLLOW_THROUGH";
      case P75_AMD_REASON_FAILED_FOLLOW_THROUGH: return "FAILED_FOLLOW_THROUGH";
      case P75_AMD_REASON_M4_BOS_MISSING: return "M4_BOS_MISSING";
      case P75_AMD_REASON_WRONG_SIDE_BREAK: return "WRONG_SIDE_BREAK";
      case P75_AMD_REASON_SEQUENCE_EXPIRED: return "SEQUENCE_EXPIRED";
      case P75_AMD_REASON_DATA_GAP: return "DATA_GAP";
      case P75_AMD_REASON_INVALID_CANDLE: return "INVALID_CANDLE";
      case P75_AMD_REASON_DUPLICATE_OR_OUT_OF_ORDER: return "DUPLICATE_OR_OUT_OF_ORDER";
      case P75_AMD_REASON_INSUFFICIENT_HISTORY: return "INSUFFICIENT_HISTORY";
     }
   return "UNKNOWN_REASON";
  }

string P75MakeAMDSequenceId(const string symbol,const ENUM_TIMEFRAMES timeframe,
                            const datetime range_start,const int ordinal)
  { return StringFormat("AMD|%s|%s|%I64d|%d",symbol,EnumToString(timeframe),(long)range_start,ordinal); }

#endif
