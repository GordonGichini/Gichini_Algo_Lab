#ifndef PULSE75_M6_TYPES_MQH
#define PULSE75_M6_TYPES_MQH

#include "AMDTypes.mqh"

enum P75M6LevelType { P75_M6_BSL=0, P75_M6_SSL, P75_M6_EQH, P75_M6_EQL };
enum P75M6LevelState { P75_M6_LEVEL_ACTIVE=0, P75_M6_LEVEL_SWEEP_PENDING,
                       P75_M6_LEVEL_SWEPT, P75_M6_LEVEL_BROKEN,
                       P75_M6_LEVEL_UNAVAILABLE };
enum P75M6FVGDirection { P75_M6_FVG_BULLISH=1, P75_M6_FVG_BEARISH=-1 };
enum P75M6FVGState { P75_M6_FVG_ACTIVE=0, P75_M6_FVG_MITIGATED,
                     P75_M6_FVG_CE_REACHED, P75_M6_FVG_FILLED,
                     P75_M6_FVG_INVALIDATED, P75_M6_FVG_UNAVAILABLE };
enum P75M6EventKind { P75_M6_EVENT_LEVEL_ADDED=0, P75_M6_EVENT_LEVEL_CLUSTERED,
                      P75_M6_EVENT_SWEEP_CANDIDATE, P75_M6_EVENT_SWEEP_CONFIRMED,
                      P75_M6_EVENT_SWEEP_CANCELLED, P75_M6_EVENT_LEVEL_BROKEN,
                      P75_M6_EVENT_LEVEL_UNAVAILABLE, P75_M6_EVENT_FVG_FORMED,
                      P75_M6_EVENT_FVG_MITIGATED, P75_M6_EVENT_FVG_CE_REACHED,
                      P75_M6_EVENT_FVG_FILLED, P75_M6_EVENT_FVG_INVALIDATED,
                      P75_M6_EVENT_FVG_UNAVAILABLE, P75_M6_EVENT_CAPACITY_EXHAUSTED };

struct P75M6Config
  {
   int equal_tolerance_ticks;
   int minimum_cluster_members;
   int minimum_sweep_penetration_ticks;
   int reclaim_window_bars;
   int minimum_fvg_ticks;
   int level_capacity;
   int fvg_capacity;
  };

struct P75LiquidityLevel
  {
   string id, symbol, member_ids;
   ENUM_TIMEFRAMES timeframe;
   P75M6LevelType type;
   P75M6LevelState state;
   double boundary, minimum_price, maximum_price, pending_extreme;
   int member_count, pending_age;
   datetime known_at, pending_at, swept_at, terminal_at;
  };

struct P75FVGRecord
  {
   string id, symbol;
   ENUM_TIMEFRAMES timeframe;
   P75M6FVGDirection direction;
   P75M6FVGState state;
   double lower, upper, ce, width;
   datetime first_at, middle_at, third_at, confirmation_at;
   datetime mitigated_at, ce_at, filled_at, invalidated_at;
  };

struct P75M6Event
  {
   string id, object_id, symbol;
   ENUM_TIMEFRAMES timeframe;
   P75M6EventKind kind;
   datetime candle_at, known_at;
   double price, penetration_ticks;
   P75M6LevelState prior_level_state, level_state;
   P75M6FVGState prior_fvg_state, fvg_state;
   P75AMDState amd_state; // Read-only H4 annotation; UNKNOWN elsewhere.
   bool price_pattern_hypothesis;
  };

void P75M6DefaultConfig(P75M6Config &c)
  {
   c.equal_tolerance_ticks=1; c.minimum_cluster_members=2;
   c.minimum_sweep_penetration_ticks=1; c.reclaim_window_bars=1;
   c.minimum_fvg_ticks=1; c.level_capacity=128; c.fvg_capacity=256;
  }

string P75M6MakeLevelId(const P75Swing &s)
  { return StringFormat("M6L|%s|%s|%s",s.symbol,EnumToString(s.timeframe),s.id); }
string P75M6MakeFVGId(const P75Candle &a,const P75Candle &b,const P75Candle &c,const int direction)
  { return StringFormat("M6F|%s|%s|%d|%I64d|%I64d|%I64d",c.symbol,EnumToString(c.timeframe),direction,(long)a.timestamp,(long)b.timestamp,(long)c.timestamp); }
string P75M6EventName(const P75M6EventKind kind)
  {
   switch(kind)
     {
      case P75_M6_EVENT_LEVEL_ADDED: return "LEVEL_ADDED";
      case P75_M6_EVENT_LEVEL_CLUSTERED: return "LEVEL_CLUSTERED";
      case P75_M6_EVENT_SWEEP_CANDIDATE: return "SWEEP_CANDIDATE";
      case P75_M6_EVENT_SWEEP_CONFIRMED: return "SWEEP_CONFIRMED";
      case P75_M6_EVENT_SWEEP_CANCELLED: return "SWEEP_CANCELLED";
      case P75_M6_EVENT_LEVEL_BROKEN: return "LEVEL_BROKEN";
      case P75_M6_EVENT_LEVEL_UNAVAILABLE: return "LEVEL_UNAVAILABLE";
      case P75_M6_EVENT_FVG_FORMED: return "FVG_FORMED";
      case P75_M6_EVENT_FVG_MITIGATED: return "FVG_MITIGATED";
      case P75_M6_EVENT_FVG_CE_REACHED: return "FVG_CE_REACHED";
      case P75_M6_EVENT_FVG_FILLED: return "FVG_FILLED";
      case P75_M6_EVENT_FVG_INVALIDATED: return "FVG_INVALIDATED";
      case P75_M6_EVENT_FVG_UNAVAILABLE: return "FVG_UNAVAILABLE";
      case P75_M6_EVENT_CAPACITY_EXHAUSTED: return "CAPACITY_EXHAUSTED";
     }
   return "UNKNOWN";
  }

#endif
