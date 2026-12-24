#property strict
#property script_show_inputs
#property description "Deterministic signal-only tests for PULSE75 M6"

#define PULSE75_M6_TESTING 1
#include "..\Include\PULSE75\LiquidityFVGEngine.mqh"

int checks=0, failures=0;
void Check(const bool condition,const string name)
  { checks++; if(condition) Print("PASS: ",name); else { failures++; Print("FAIL: ",name); } }

void Candle(P75Candle &c,const string symbol,const ENUM_TIMEFRAMES timeframe,const datetime at,
            const double open,const double high,const double low,const double close)
  {
   ZeroMemory(c); c.symbol=symbol; c.timeframe=timeframe; c.timestamp=at;
   c.open=open; c.high=high; c.low=low; c.close=close; c.tick_volume=1; c.valid=true;
  }

void Swing(P75Swing &s,const string id,const ENUM_TIMEFRAMES timeframe,const double price,
           const datetime confirmed,const P75SwingDirection direction)
  {
   ZeroMemory(s); s.id=id; s.symbol="TEST"; s.timeframe=timeframe;
   s.price=price; s.confirmation_candle_timestamp=confirmed; s.direction=direction; s.valid=true;
  }

bool PrimeFVG(CFVGEngine &engine,const P75M6Config &config,const bool bullish,
              const datetime start,const int step,P75M6Event &events[])
  {
   if(!engine.Initialize("TEST",PERIOD_M15,0.01,config)) return false;
   P75Candle a,b,c;
   if(bullish)
     {
      Candle(a,"TEST",PERIOD_M15,start,99,100,98,99);
      Candle(b,"TEST",PERIOD_M15,start+step,100,102,99,101);
      Candle(c,"TEST",PERIOD_M15,start+2*step,102,103,100.02,102);
     }
   else
     {
      Candle(a,"TEST",PERIOD_M15,start,101,102,100,101);
      Candle(b,"TEST",PERIOD_M15,start+step,99,100,98,99);
      Candle(c,"TEST",PERIOD_M15,start+2*step,97,99.98,96,97);
     }
   ArrayResize(events,0); engine.Process(a,events); engine.Process(b,events); engine.Process(c,events);
   return (engine.Count()==1);
  }

int ObjectEventCount(const P75M6Event &events[],const string object_id)
  {
   int count=0;
   for(int i=0;i<ArraySize(events);i++) if(events[i].object_id==object_id) count++;
   return count;
  }

P75M6EventKind ObjectEventKindAt(const P75M6Event &events[],const string object_id,const int ordinal)
  {
   int found=0;
   for(int i=0;i<ArraySize(events);i++)
      if(events[i].object_id==object_id)
        { if(found==ordinal) return events[i].kind; found++; }
   return P75_M6_EVENT_CAPACITY_EXHAUSTED;
  }

void OnStart()
  {
   P75M6Config config; P75M6DefaultConfig(config);
   CLiquidityEngine liquidity;
   Check(liquidity.Initialize("TEST",PERIOD_M15,0.01,config),"valid liquidity initialization");
   P75M6Event events[]; P75Swing s; Swing(s,"h1",PERIOD_M15,100.0,1000,P75_SWING_HIGH);
   Check(liquidity.AddSwing(s,events) && liquidity.Count()==1,"confirmed high creates one BSL level");
   Check(!liquidity.AddSwing(s,events) && liquidity.Count()==1,"duplicate swing is ignored");
   Swing(s,"h2",PERIOD_M15,100.01,1900,P75_SWING_HIGH);
   Check(liquidity.AddSwing(s,events),"second confirmed high joins tolerance cluster");
   P75LiquidityLevel level; liquidity.Get(0,level);
   Check(level.type==P75_M6_EQH && level.member_count==2 && MathAbs(level.boundary-100.01)<1e-8,
         "EQH uses member count and outer high boundary");
   P75Candle c; Candle(c,"TEST",PERIOD_M15,1900,100,100.05,99.9,99.95);
   ArrayResize(events,0); liquidity.Process(c,events); liquidity.Get(0,level);
   Check(level.state==P75_M6_LEVEL_ACTIVE && ArraySize(events)==0,"same confirmation candle cannot sweep newly known pool");
   Candle(c,"TEST",PERIOD_M15,2800,100,100.02,99.9,99.99);
   ArrayResize(events,0); liquidity.Process(c,events); liquidity.Get(0,level);
   Check(level.state==P75_M6_LEVEL_SWEPT,"one tick penetration and same-candle reclaim confirms sweep");

   CLiquidityEngine pending; pending.Initialize("TEST",PERIOD_M15,0.01,config);
   Swing(s,"p1",PERIOD_M15,50,1000,P75_SWING_HIGH); pending.AddSwing(s,events);
   Candle(c,"TEST",PERIOD_M15,1900,50,50.02,49.9,50.02);
   ArrayResize(events,0); pending.Process(c,events); pending.Get(0,level);
   Check(level.state==P75_M6_LEVEL_SWEEP_PENDING,"unreclaimed penetration remains pending");
   Candle(c,"TEST",PERIOD_M15,2800,50,50.01,49.9,49.99);
   ArrayResize(events,0); pending.Process(c,events); pending.Get(0,level);
   Check(level.state==P75_M6_LEVEL_SWEPT,"next closed candle reclaim confirms pending sweep");

   CFVGEngine fvg; Check(fvg.Initialize("TEST",PERIOD_M15,0.01,config),"valid FVG initialization");
   int step=PeriodSeconds(PERIOD_M15); P75Candle a,b,d;
   Candle(a,"TEST",PERIOD_M15,10000,99,100,98,99);
   Candle(b,"TEST",PERIOD_M15,10000+step,100,102,99,101);
   Candle(d,"TEST",PERIOD_M15,10000+2*step,102,103,100.02,102);
   ArrayResize(events,0); fvg.Process(a,events); fvg.Process(b,events); fvg.Process(d,events);
   Check(fvg.Count()==1,"three contiguous closed candles form bullish FVG");
   P75FVGRecord zone; fvg.Get(0,zone);
   Check(zone.direction==P75_M6_FVG_BULLISH && MathAbs(zone.lower-100.0)<1e-8 &&
         MathAbs(zone.upper-100.02)<1e-8 && MathAbs(zone.ce-100.01)<1e-8,
         "bullish zone boundaries and CE are correct");
   Candle(c,"TEST",PERIOD_M15,10000+3*step,100.5,100.6,99.9,99.9);
   ArrayResize(events,0); fvg.Process(c,events); fvg.Get(0,zone);
   Check(zone.state==P75_M6_FVG_INVALIDATED && ArraySize(events)>=4,
         "single-candle traversal emits milestones then invalidation");
   Check(events[0].kind==P75_M6_EVENT_FVG_MITIGATED && events[1].kind==P75_M6_EVENT_FVG_CE_REACHED &&
         events[2].kind==P75_M6_EVENT_FVG_FILLED && events[3].kind==P75_M6_EVENT_FVG_INVALIDATED,
         "same-candle lifecycle event order is deterministic");

   CFVGEngine bearish; bearish.Initialize("TEST",PERIOD_M15,0.01,config);
   Candle(a,"TEST",PERIOD_M15,20000,101,102,100,101);
   Candle(b,"TEST",PERIOD_M15,20000+step,99,100,98,99);
   Candle(d,"TEST",PERIOD_M15,20000+2*step,97,99.98,96,97);
   ArrayResize(events,0); bearish.Process(a,events); bearish.Process(b,events); bearish.Process(d,events);
   Check(bearish.Count()==1,"three contiguous closed candles form bearish FVG");
   bearish.Get(0,zone);
   Check(zone.direction==P75_M6_FVG_BEARISH && MathAbs(zone.lower-99.98)<1e-8 &&
         MathAbs(zone.upper-100.0)<1e-8 && MathAbs(zone.ce-99.99)<1e-8,
         "bearish zone boundaries and CE are correct");

   CFVGEngine gap; gap.Initialize("TEST",PERIOD_M15,0.01,config);
   Candle(a,"TEST",PERIOD_M15,30000,99,100,98,99);
   Candle(b,"TEST",PERIOD_M15,30000+step,100,102,99,101);
   Candle(d,"TEST",PERIOD_M15,30000+2*step,102,103,100.02,102);
   ArrayResize(events,0); gap.Process(a,events); gap.Process(b,events); gap.Process(d,events);
   Candle(c,"TEST",PERIOD_M15,30000+4*step,100,101,99,100);
   ArrayResize(events,0); gap.Process(c,events); gap.Get(0,zone);
   Check(zone.state==P75_M6_FVG_UNAVAILABLE,"missing timeframe candle invalidates active FVG evidence");

   CLiquidityEngine eql; P75M6Config eql_config; P75M6DefaultConfig(eql_config);
   Check(eql.Initialize("TEST",PERIOD_M15,0.01,eql_config),"EQL fixture initialization");
   Swing(s,"l1",PERIOD_M15,90.00,40000,P75_SWING_LOW); Check(eql.AddSwing(s,events),"first SSL swing accepted");
   Swing(s,"l2",PERIOD_M15,90.01,40900,P75_SWING_LOW); Check(eql.AddSwing(s,events),"within-tolerance low joins cluster");
   eql.Get(0,level);
   Check(level.type==P75_M6_EQL && MathAbs(level.boundary-90.00)<1e-8,"EQL uses outer low boundary");
   Swing(s,"l3",PERIOD_M15,90.03,41800,P75_SWING_LOW); Check(eql.AddSwing(s,events),"outside-tolerance low remains a new level");
   Check(eql.Count()==2,"outside-tolerance low does not join EQL cluster");

   CFVGEngine invalidation; P75FVGRecord target; P75Candle invalidation_candle,repeat_candle;
   datetime scenario=50000;
   Check(PrimeFVG(invalidation,config,false,scenario,step,events),"bearish invalidation fixture forms one target FVG");
   invalidation.Get(0,target);
   Candle(invalidation_candle,"TEST",PERIOD_M15,scenario+3*step,100.02,100.03,100.01,100.02);
   ArrayResize(events,0); invalidation.Process(invalidation_candle,events); invalidation.Get(0,target);
   Check(target.state==P75_M6_FVG_INVALIDATED &&
         ObjectEventCount(events,target.id)==1 &&
         ObjectEventKindAt(events,target.id,0)==P75_M6_EVENT_FVG_INVALIDATED,
         "bearish gap-open invalidation without entering the FVG has no false mitigation or fill");
   repeat_candle=invalidation_candle; ArrayResize(events,0); invalidation.Process(repeat_candle,events);
   invalidation.Get(0,target);
   Check(ArraySize(events)==0 && target.state==P75_M6_FVG_INVALIDATED,
         "repeated bearish invalidation candle emits no duplicate transition");

   Check(PrimeFVG(invalidation,config,true,scenario+10000,step,events),"bullish invalidation fixture forms one target FVG");
   invalidation.Get(0,target);
   Candle(invalidation_candle,"TEST",PERIOD_M15,scenario+10000+3*step,99.98,99.99,99.97,99.98);
   ArrayResize(events,0); invalidation.Process(invalidation_candle,events); invalidation.Get(0,target);
   Check(target.state==P75_M6_FVG_INVALIDATED &&
         ObjectEventCount(events,target.id)==1 &&
         ObjectEventKindAt(events,target.id,0)==P75_M6_EVENT_FVG_INVALIDATED,
         "bullish gap-open invalidation without entering the FVG has no false mitigation or fill");
   repeat_candle=invalidation_candle; ArrayResize(events,0); invalidation.Process(repeat_candle,events);
   invalidation.Get(0,target);
   Check(ArraySize(events)==0 && target.state==P75_M6_FVG_INVALIDATED,
         "repeated bullish invalidation candle emits no duplicate transition");

   scenario+=20000;
   Check(PrimeFVG(invalidation,config,false,scenario,step,events),"bearish mitigation fixture forms one target FVG");
   invalidation.Get(0,target);
   Candle(a,"TEST",PERIOD_M15,scenario+3*step,99.975,99.985,99.97,99.985);
   Candle(b,"TEST",PERIOD_M15,scenario+4*step,100.02,100.03,100.01,100.02);
   ArrayResize(events,0); invalidation.Process(a,events); invalidation.Process(b,events); invalidation.Get(0,target);
   Check(target.state==P75_M6_FVG_INVALIDATED && ObjectEventCount(events,target.id)==2 &&
         ObjectEventKindAt(events,target.id,0)==P75_M6_EVENT_FVG_MITIGATED &&
         ObjectEventKindAt(events,target.id,1)==P75_M6_EVENT_FVG_INVALIDATED,
         "bearish invalidation after mitigation preserves MITIGATED then INVALIDATED");

   Check(PrimeFVG(invalidation,config,true,scenario+10000,step,events),"bullish mitigation fixture forms one target FVG");
   invalidation.Get(0,target);
   Candle(a,"TEST",PERIOD_M15,scenario+10000+3*step,100.025,100.03,100.015,100.025);
   Candle(b,"TEST",PERIOD_M15,scenario+10000+4*step,99.98,99.99,99.97,99.98);
   ArrayResize(events,0); invalidation.Process(a,events); invalidation.Process(b,events); invalidation.Get(0,target);
   Check(target.state==P75_M6_FVG_INVALIDATED && ObjectEventCount(events,target.id)==2 &&
         ObjectEventKindAt(events,target.id,0)==P75_M6_EVENT_FVG_MITIGATED &&
         ObjectEventKindAt(events,target.id,1)==P75_M6_EVENT_FVG_INVALIDATED,
         "bullish invalidation after mitigation preserves MITIGATED then INVALIDATED");

   scenario+=20000;
   Check(PrimeFVG(invalidation,config,false,scenario,step,events),"bearish traversal fixture forms one target FVG");
   invalidation.Get(0,target);
   Candle(invalidation_candle,"TEST",PERIOD_M15,scenario+3*step,99.97,100.03,99.96,100.02);
   ArrayResize(events,0); invalidation.Process(invalidation_candle,events); invalidation.Get(0,target);
   Check(target.state==P75_M6_FVG_INVALIDATED && ObjectEventCount(events,target.id)==4 &&
         ObjectEventKindAt(events,target.id,0)==P75_M6_EVENT_FVG_MITIGATED &&
         ObjectEventKindAt(events,target.id,1)==P75_M6_EVENT_FVG_CE_REACHED &&
         ObjectEventKindAt(events,target.id,2)==P75_M6_EVENT_FVG_FILLED &&
         ObjectEventKindAt(events,target.id,3)==P75_M6_EVENT_FVG_INVALIDATED,
         "bearish full traversal then close invalidation preserves milestone order");

   Check(PrimeFVG(invalidation,config,true,scenario+10000,step,events),"bullish traversal fixture forms one target FVG");
   invalidation.Get(0,target);
   Candle(invalidation_candle,"TEST",PERIOD_M15,scenario+10000+3*step,100.03,100.04,99.97,99.98);
   ArrayResize(events,0); invalidation.Process(invalidation_candle,events); invalidation.Get(0,target);
   Check(target.state==P75_M6_FVG_INVALIDATED && ObjectEventCount(events,target.id)==4 &&
         ObjectEventKindAt(events,target.id,0)==P75_M6_EVENT_FVG_MITIGATED &&
         ObjectEventKindAt(events,target.id,1)==P75_M6_EVENT_FVG_CE_REACHED &&
         ObjectEventKindAt(events,target.id,2)==P75_M6_EVENT_FVG_FILLED &&
         ObjectEventKindAt(events,target.id,3)==P75_M6_EVENT_FVG_INVALIDATED,
         "bullish full traversal then close invalidation preserves milestone order");

   P75M6Config capped; P75M6DefaultConfig(capped); capped.level_capacity=1;
   CLiquidityEngine capped_levels; capped_levels.Initialize("TEST",PERIOD_M15,0.01,capped);
   Swing(s,"cap-h1",PERIOD_M15,70,60000,P75_SWING_HIGH); capped_levels.AddSwing(s,events);
   Swing(s,"cap-h2",PERIOD_M15,80,60900,P75_SWING_HIGH);
   ArrayResize(events,0); Check(!capped_levels.AddSwing(s,events),"active liquidity capacity refuses new level");
   Check(capped_levels.Count()==1 && ArraySize(events)==1 && events[0].kind==P75_M6_EVENT_CAPACITY_EXHAUSTED,
         "liquidity capacity exhaustion is explicit and preserves active level");
   ArrayResize(events,0); capped_levels.MarkGap(61800,events);
   Swing(s,"cap-h2",PERIOD_M15,80,62700,P75_SWING_HIGH);
   Check(capped_levels.AddSwing(s,events) && capped_levels.Count()==1,"terminal liquidity record is evicted for new level");
   capped_levels.Get(0,level);
   Check(level.member_ids=="cap-h2","capacity eviction does not remove the new active level");

   P75M6Config one_fvg; P75M6DefaultConfig(one_fvg); one_fvg.fvg_capacity=1;
   CFVGEngine capped_fvg; capped_fvg.Initialize("TEST",PERIOD_M15,0.01,one_fvg);
   datetime base=70000;
   Candle(a,"TEST",PERIOD_M15,base,99,100,98,99);
   Candle(b,"TEST",PERIOD_M15,base+step,100,102,99,101);
   Candle(d,"TEST",PERIOD_M15,base+2*step,102,103,100.02,102);
   ArrayResize(events,0); capped_fvg.Process(a,events); capped_fvg.Process(b,events); capped_fvg.Process(d,events);
   Candle(a,"TEST",PERIOD_M15,base+3*step,109,110,108,109);
   Candle(b,"TEST",PERIOD_M15,base+4*step,110,111,109,110);
   Candle(d,"TEST",PERIOD_M15,base+5*step,111,112,110.02,111);
   ArrayResize(events,0); capped_fvg.Process(a,events); capped_fvg.Process(b,events); capped_fvg.Process(d,events);
   bool fvg_capacity_reported=false;
   for(int i=0;i<ArraySize(events);i++) if(events[i].kind==P75_M6_EVENT_CAPACITY_EXHAUSTED) fvg_capacity_reported=true;
   Check(capped_fvg.Count()==1 && fvg_capacity_reported,"active FVG capacity exhaustion is explicit");
   Candle(c,"TEST",PERIOD_M15,base+6*step,101,111,99.9,99.9);
   ArrayResize(events,0); capped_fvg.Process(c,events);
   Candle(a,"TEST",PERIOD_M15,base+7*step,111.8,112,111.5,111.8);
   Candle(b,"TEST",PERIOD_M15,base+8*step,112,113,110.5,112);
   Candle(d,"TEST",PERIOD_M15,base+9*step,113,114,112.02,113);
   ArrayResize(events,0); capped_fvg.Process(a,events); capped_fvg.Process(b,events); capped_fvg.Process(d,events);
   capped_fvg.Get(0,zone);
   Check(capped_fvg.Count()==1 && zone.third_at==base+9*step,
         "terminal FVG is evicted oldest-first while active records stay bounded");

   CM6Engine coordinator; Check(coordinator.InitializeTest("TEST",0.01,config),
                               "test seam initializes all five real M6 series");
   P75Candle replay[]; ArrayResize(replay,2);
   Candle(replay[0],"TEST",PERIOD_M15,90000,99,100,98,99);
   Candle(replay[1],"TEST",PERIOD_M15,90000+step,100,100.01,99.9,99.98);
   P75Swing replay_swings[]; ArrayResize(replay_swings,2);
   Swing(replay_swings[0],"prior-high",PERIOD_M15,100,90000,P75_SWING_HIGH);
   Swing(replay_swings[1],"same-bar-high",PERIOD_M15,99.99,90000+step,P75_SWING_HIGH);
   P75M6Event published[];
   Check(coordinator.ReplayTestRecords(PERIOD_M15,replay,replay_swings,published),
         "coordinator replays synthetic M2/M4 records through production core");
   Check(coordinator.ReplayCount(PERIOD_M15)==2 && coordinator.LastProcessed(PERIOD_M15)==replay[1].timestamp,
         "startup diagnostics retain replay count and final cursor");
   Check(ArraySize(published)==0,"startup replay publishes no live notifications");
   P75LiquidityLevel replay_level_a,replay_level_b;
   coordinator.GetLevel(PERIOD_M15,0,replay_level_a); coordinator.GetLevel(PERIOD_M15,1,replay_level_b);
   Check(replay_level_a.state==P75_M6_LEVEL_SWEPT &&
         replay_level_b.id==P75M6MakeLevelId(replay_swings[1]) &&
         replay_level_b.state==P75_M6_LEVEL_ACTIVE,
         "existing level is processed before same-candle swing admission");
   ArrayResize(events,0);
   Check(!coordinator.ProcessTestCandle(replay[1],replay_swings,events) && ArraySize(events)==0,
         "repeated M6 candle is rejected without duplicate transitions");
   P75Candle same_time_h1; Candle(same_time_h1,"TEST",PERIOD_H1,replay[1].timestamp,199,200,198,199);
   P75Swing h1_swings[]; ArrayResize(h1_swings,1);
   Swing(h1_swings[0],"prior-high",PERIOD_H1,200,replay[1].timestamp,P75_SWING_HIGH);
   ArrayResize(events,0);
   Check(coordinator.ProcessTestCandle(same_time_h1,h1_swings,events),
         "same timestamp is independently accepted on H1");
   Check(coordinator.LevelCount(PERIOD_H1)==1 && coordinator.LevelCount(PERIOD_M15)==2,
         "identical swing identifier remains isolated by timeframe");
   Check(coordinator.LastProcessed(PERIOD_H1)==replay[1].timestamp &&
         coordinator.LastProcessed(PERIOD_M15)==replay[1].timestamp,
         "timeframe cursors advance independently");
   Print("PULSE75 M6 SELF-TEST ",(failures==0 ? "PASSED" : "FAILED")," checks=",checks," failures=",failures,
         "; no signals or orders submitted");
  }
