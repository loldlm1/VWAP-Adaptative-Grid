#ifndef VG_FOUNDATION_TESTS_MQH
#define VG_FOUNDATION_TESTS_MQH

#include "Signals.mqh"
#include "BasketPlan.mqh"
#include "Research.mqh"
#include "ExitPolicy.mqh"
#include "Execution.mqh"
#include "Planning.mqh"
#include "MarketRegime.mqh"
#include "Profiles.mqh"
#include "ExtendedGeometry.mqh"
#include "ExtendedPlanning.mqh"
#include "OpportunityResearch.mqh"
#include "GeometryReplay.mqh"
#include "DurableMemory.mqh"
#include "StructuralClosure.mqh"
#include "CloseReconciliation.mqh"
#include "OperationalState.mqh"

// --- Shared assertions and fixtures ---
int g_failures=0;
int g_checks=0;
void Check(const bool ok,const string name)
  {
   g_checks++;
   if(!ok)
     {
      g_failures++;
      Print("FAIL: ",name);
     }
   else Print("PASS: ",name);
  }

void SetBar(MqlRates &r,const datetime time,const double price,const long volume)
  {
   ZeroMemory(r);
   r.time=time;
   r.open=price;
   r.high=price;
   r.low=price;
   r.close=price;
   r.tick_volume=volume;
  }

// --- Market foundations ---
void WeightedObservations()
  {
   MqlRates r[3];
   const datetime start=D'2026.11.23 10:00:00';
   SetBar(r[0],start,100.0,1);
   SetBar(r[1],start+60,104.0,3);
   // Non-flat OHLC bars distinguish HLC3 from close-only calculations.
   r[0].high=104.0; r[0].low=97.0; r[0].close=99.0;
   r[1].high=109.0; r[1].low=101.0; r[1].close=102.0;
   SetBar(r[2],start+120,1000.0,999);
   VGVWAPPair pair;
   VGResetPair(pair);
   VGVWAPSnapshot m,s;
   bool ok=VGApplyClosedBars(pair,r,3,start+120,PERIOD_D1,PERIOD_H1);
   VGSnapshot(pair.macro,start+120,PERIOD_D1,m);
   VGSnapshot(pair.micro,start+120,PERIOD_H1,s);
   // Independent weighted arithmetic: (100+3*104)/4=103,
   // variance=((100-103)^2+3*(104-103)^2)/4=3.
   Check(ok && m.valid && s.valid && MathAbs(m.value-103.0)<1e-10 &&
         MathAbs(s.value-103.0)<1e-10 && MathAbs(s.sigma-1.7320508075688772)<1e-10,
         "Closed observations only; weighted mean 103 and population variance 3");
   ok=VGApplyClosedBars(pair,r,3,start+120,PERIOD_D1,PERIOD_H1);
   VGSnapshot(pair.macro,start+120,PERIOD_D1,m);
   Check(ok && m.valid && MathAbs(m.value-103.0)<1e-10,
         "Overlapping history does not double count");
   VGSnapshot(pair.micro,start+3600,PERIOD_H1,s);
   VGSnapshot(pair.macro,start+3600,PERIOD_D1,m);
   Check(!s.valid && m.valid,"New micro anchor unavailable before first closed observation");
   MqlRates next[1];
   SetBar(next[0],start+3600,110.0,1);
   ok=VGApplyClosedBars(pair,next,1,start+3660,PERIOD_D1,PERIOD_H1);
   VGSnapshot(pair.micro,start+3660,PERIOD_H1,s);
   VGSnapshot(pair.macro,start+3660,PERIOD_D1,m);
   Check(ok && s.valid && MathAbs(s.value-110.0)<1e-10 && s.sigma==0.0 &&
         MathAbs(m.value-104.4)<1e-10,"Micro resets independently; macro remains cumulative");
   VGSnapshot(pair.macro,D'2026.11.24 00:00:00',PERIOD_D1,m);
   Check(!m.valid,"Macro reset does not carry prior anchor");
   VGResetPair(pair);
   SetBar(next[0],start,100.0,0);
   ok=VGApplyClosedBars(pair,next,1,start+60,PERIOD_D1,PERIOD_H1);
   VGSnapshot(pair.micro,start+60,PERIOD_H1,s);
   Check(ok && !s.valid,"Zero volume is not a valid VWAP");
  }

void PivotVectors()
  {
   MqlRates r;
   ZeroMemory(r);
   r.time=D'2026.11.23 09:00:00';
   r.high=110.0;
   r.low=90.0;
   r.close=100.0;
   const datetime anchor=r.time+3600;
   VGPivotLadder l;
   bool ok=VGBuildLadder(r,anchor,Classic,0.01,l);
   Check(ok && l.count==7 && MathAbs(l.prices[0]-60.0)<1e-8 &&
         MathAbs(l.prices[3]-100.0)<1e-8 && MathAbs(l.prices[6]-140.0)<1e-8,
         "Classic convention: P=100, S3=60, R3=140");
   ok=VGBuildLadder(r,anchor,Fibonacci,0.01,l);
   Check(ok && l.count==7 && MathAbs(l.prices[0]-80.0)<1e-8 &&
         MathAbs(l.prices[2]-92.36)<1e-8 && MathAbs(l.prices[5]-112.36)<1e-8,
         "Fibonacci ordered real levels");
   r.close=105.0; // P would be 101.666..., not C.
   ok=VGBuildLadder(r,anchor,Camarilla,0.01,l);
   Check(ok && l.count==9 && MathAbs(l.prices[0]-94.0)<1e-8 &&
         MathAbs(l.prices[4]-105.0)<1e-8 && MathAbs(l.prices[8]-116.0)<1e-8,
         "Camarilla uses C and eight references, not conventional P");
   ok=VGBuildLadder(r,anchor,Camarilla,5.0,l);
   Check(ok && l.count==5,"Tick-size normalization deduplicates distinct theoretical pivots");
   r.high=r.low;
   Check(!VGBuildLadder(r,anchor,Classic,0.01,l),"Invalid range rejected");
  }

void CrossingScenarios()
  {
   CVGEntrySignals engine;
   VGPivotLadder ladder;
   VGClearLadder(ladder);
   ladder.period=D'2026.11.23 10:00:00';
   ladder.source=ladder.period-3600;
   ladder.count=3;
   ladder.prices[0]=95.0;
   ladder.prices[1]=100.0;
   ladder.prices[2]=105.0;
   VGVWAPSnapshot macro,micro;
   macro.valid=true; macro.value=90.0; macro.sigma=1.0; macro.anchor=ladder.period;
   micro.valid=true; micro.value=110.0; micro.sigma=2.0; micro.anchor=ladder.period;
   VGEntrySignal signal;
   engine.Evaluate(106.0,106.2,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Initial quote establishes baseline");
   engine.Evaluate(94.7,94.9,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_BUY && signal.pivot==95.0 && signal.quote==94.9,
         "Downward multi-level BUY uses last eligible crossed pivot and Ask");
   engine.Evaluate(94.7,94.9,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Stationary quote cannot duplicate signal");
   engine.Evaluate(105.8,106.0,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Initial BUY cannot trigger on upward crossing");
   engine.Evaluate(99.8,100.0,macro,micro,ladder,BANDS,2.0,false,signal);
   engine.Evaluate(94.7,94.9,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Restored eligibility does not replay missed crossing");

   engine.Reset();
   macro.value=120.0;
   micro.value=90.0;
   engine.Evaluate(94.0,94.2,macro,micro,ladder,BANDS,2.0,true,signal);
   engine.Evaluate(105.0,105.2,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_SELL && signal.pivot==105.0 && signal.quote==105.0,
         "Upward multi-level SELL uses last eligible crossed pivot and Bid");
   ladder.period+=3600;
   engine.Evaluate(94.0,94.2,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Changed ladder establishes new baseline");

   engine.Reset();
   macro.value=90.0;
   micro.value=102.0;
   micro.sigma=2.0;
   engine.Evaluate(100.8,101.0,macro,micro,ladder,BANDS,2.0,true,signal);
   engine.Evaluate(99.8,100.0,macro,micro,ladder,BANDS,2.0,true,signal);
   Check(signal.direction==VG_NEUTRAL,"BANDS excludes a pivot inside lower envelope");
   engine.Reset();
   engine.Evaluate(100.8,101.0,macro,micro,ladder,VWAP,2.0,true,signal);
   engine.Evaluate(99.8,100.0,macro,micro,ladder,VWAP,2.0,true,signal);
   Check(signal.direction==VG_BUY && signal.pivot==100.0,"VWAP mode permits eligible pivot below mean");
   micro.valid=false;
   engine.Evaluate(99.0,99.2,macro,micro,ladder,VWAP,2.0,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Missing snapshot blocks signal");
  }

// --- Basket planning and risk mathematics ---
void BasketPlanScenarios()
  {
   VGPivotLadder l;
   VGClearLadder(l);
   l.count=9;
   for(int i=0;i<9;i++) l.prices[i]=60.0+5.0*i;
   VGConfig cfg;
   ZeroMemory(cfg);
   cfg.max_levels=6; cfg.fixed_tp_max=2; cfg.recovery_offset=2; cfg.invalidation_offset=1;
   VGEntrySignal s;
   s.direction=VG_BUY; s.pivot_index=6; s.pivot=90.0;
   VGPlan p;
   const bool valid=VGBuildPlan(l,s,cfg,p);
   Check(valid && p.depth==6 && VGInvalidation(p)==60.0 && VGLevelIndex(p,6)==1,
         "BUY structural depth reserves real invalidation");
   Check(valid && VGRecoveryIndex(p,6,2)==3 && !VGBoundaryReached(p,60.01) &&
         VGBoundaryReached(p,60.0),"Recovery offset and exact invalidation boundary");
   s.direction=VG_SELL; s.pivot_index=2; s.pivot=70.0;
   Check(VGBuildPlan(l,s,cfg,p) && p.depth==6 && VGInvalidation(p)==100.0,
         "SELL mirrors adverse structure");
   s.direction=VG_BUY; s.pivot_index=0; s.pivot=60.0;
   Check(!VGBuildPlan(l,s,cfg,p),"No adverse invalidation rejects plan");
   double volume;
   Check(VGRoundVolumeUp(0.021,0.01,1.0,0.01,volume) && MathAbs(volume-0.03)<1e-9,
         "Required volume rounds upward");
   Check(!VGRoundVolumeUp(0.101,0.01,0.10,0.01,volume),
         "Broker maximum rejects rather than undersizes");
  }

void AdaptiveMathScenarios()
  {
   double volume;
   Check(VGRecoveryVolume(-12.0,100.0,0.01,0.01,1.0,0.01,volume) &&
         MathAbs(volume-0.12)<1e-9,"Net recovery requires exactly 0.12 lots");
   Check(VGRecoveryVolume(-12.01,100.0,0.01,0.01,1.0,0.01,volume) &&
         MathAbs(volume-0.13)<1e-9,"Net recovery rounds upward without truncating");
   Check(!VGRecoveryVolume(-12.01,100.0,0.01,0.01,0.12,0.01,volume),
         "Insufficient maximum volume rejects addition");
   Check(!VGRecoveryVolume(1.0,0.0,0.01,0.01,1.0,0.01,volume),
         "Nonpositive per-lot recovery gain rejects addition");
   Check(VGRecoveryVolume(0.5,100.0,0.01,0.01,1.0,0.01,volume) &&
         MathAbs(volume-0.01)<1e-9,"Already profitable target keeps base lot");
   Check(VGWithinLossCap(-100.0,100.0) && !VGWithinLossCap(-100.01,100.0) &&
         VGWithinLossCap(-10000.0,0.0),"Preventive cap and disabled extra cap");
   VGPlan plan;
   ZeroMemory(plan);
   plan.direction=VG_BUY; plan.start=6; plan.depth=6; plan.invalidation_index=0;
   plan.ladder.count=9;
   for(int i=0;i<9;i++) plan.ladder.prices[i]=70.0+5.0*i;
   Check(VGSelectCrossedAddition(plan,2,95.1,79.9)==5,
         "Adverse multi-level crossing selects final crossed level L5");
   Check(VGSelectCrossedAddition(plan,2,79.9,80.0)==5,
         "Fresh recovery crossing selects missed L5");
   Check(VGSelectCrossedAddition(plan,2,79.9,74.9)==6,
         "Direct L6 after skipped levels");
   Check(VGSelectCrossedAddition(plan,6,74.9,95.0)==0 &&
         VGSelectCrossedAddition(plan,5,80.0,90.0)==0,
         "Deeper fill permanently retires shallower missed levels");
   Check(VGReachedDepth(plan,75.0)==6,"Structural pressure is independent of fills");
   plan.direction=VG_SELL; plan.start=2; plan.invalidation_index=8;
   Check(VGSelectCrossedAddition(plan,2,85.1,100.1)==5 &&
         VGSelectCrossedAddition(plan,2,100.1,100.0)==5,
         "SELL adverse and recovery crossing symmetry");
  }

// --- Market regime ---
void RegimeScenarios()
  {
   double values[20];
   for(int i=0;i<20;i++) values[i]=(double)(20-i);
   double p80;
   Check(VGNearestRank80(values,20,p80) && p80==16.0,
         "Nearest-rank P80 uses rank 16 of 20");
   double closes[11];
   for(int i=0;i<11;i++) closes[i]=100.0-(double)i;
   double ker;
   Check(VGSignedKER(closes,11,ker) && ker==-1.0,"Signed KER adverse downward path");
   for(int i=0;i<11;i++) closes[i]=100.0;
   Check(VGSignedKER(closes,11,ker) && ker==0.0,"Flat valid KER is zero");
   VGRegimeDecision buy,sell;
   ZeroMemory(buy); ZeroMemory(sell);
   VGRegimeObserve(buy,VG_BUY,-0.8,0.2,0.1,19);
   Check(!buy.known,"Fewer than 20 comparable observations stays warmup");
   VGRegimeObserve(buy,VG_BUY,-0.8,0.2,0.1,20);
   VGRegimeObserve(sell,VG_SELL,-0.8,0.2,0.1,20);
   Check(buy.known && buy.frozen && sell.known && !sell.frozen,"Freeze is directional");
   VGRegimeObserve(sell,VG_SELL,0.8,0.1,0.1,20);
   Check(!sell.frozen,"Expansion equal to P80 does not freeze");
   VGRegimeObserve(sell,VG_SELL,0.8,-0.01,-0.02,20);
   Check(!sell.frozen,"Compression never triggers freeze");
   VGRegimeObserve(buy,VG_BUY,-0.8,0.05,0.1,20);
   Check(buy.frozen && buy.normal_count==1,"One normal bar does not thaw");
   VGRegimeUnknown(buy);
   VGRegimeObserve(buy,VG_BUY,-0.8,0.05,0.1,20);
   Check(buy.frozen && buy.normal_count==1,"Missing observations do not count toward thaw");
   VGRegimeObserve(buy,VG_BUY,0.0,0.05,0.1,20);
   Check(buy.known && !buy.frozen,"Two valid normal bars thaw directional gate");
  }

// --- Structural protection and recovery ---
void PressureTrailingScenarios()
  {
   VGPlan plan;
   ZeroMemory(plan);
   plan.direction=VG_BUY; plan.start=6; plan.depth=6; plan.invalidation_index=0;
   plan.ladder.count=9;
   for(int i=0;i<9;i++) plan.ladder.prices[i]=60.0+5.0*i;
   double price;
   long reached=VGTrailReached(plan,3,85.0);
   Check(reached==5 && VGTrailReference(plan,reached-1,price) && price==80.0,
         "BUY trailing follows reached real reference with one-level offset");
   reached=VGTrailReached(plan,3,110.0);
   Check(reached==10 && VGTrailReference(plan,reached-1,price) && price==105.0,
         "BUY trailing extends beyond last pivot at last spacing");
   Check(VGTrailReached(plan,3,80.0)==-1,"Entry reference alone is not a favorable reach");
   Check(!VGTrailImproves(VG_BUY,true,100.0,95.0) &&
         VGTrailImproves(VG_BUY,true,100.0,105.0),"BUY group stop never loosens");
   plan.direction=VG_SELL; plan.start=2; plan.invalidation_index=8;
   reached=VGTrailReached(plan,3,50.0);
   Check(reached==10 && VGTrailReference(plan,reached-1,price) && price==55.0,
         "SELL mirrored extension follows last real spacing");
   Check(!VGTrailImproves(VG_SELL,true,60.0,65.0) &&
         VGTrailImproves(VG_SELL,true,60.0,55.0),"SELL group stop never loosens");
   Check(!VGTrailCanArm(false,10.0,true) && !VGTrailCanArm(true,-0.01,true) &&
         !VGTrailCanArm(true,10.0,false) && VGTrailCanArm(true,0.0,true),
         "Trailing arm requires estimable costs, nonnegative net and broker-valid stop");
   Check(VGTrailReference(plan,0,price) && price==100.0 &&
         VGLevelIndex(plan,6)==7 && VGInvalidation(plan)==100.0,
         "Synthetic trailing references do not change adverse plan");
  }

void RecoveryScenarios()
  {
   VGPlan plan; ZeroMemory(plan);
   plan.ladder.count=9; plan.direction=VG_BUY; plan.start=7;
   plan.depth=7; plan.invalidation_index=0;
   int mask=0,deepest=0;
   Check(VGRegisterLevel(plan,1,mask,deepest) && VGCountLevels(mask)==1 && deepest==1,
         "First real fill consumes one structural level");
   Check(!VGRegisterLevel(plan,1,mask,deepest) && VGCountLevels(mask)==1,
         "Multiple deals or repeated reconciliation cannot consume a level twice");
   Check(VGRegisterLevel(plan,5,mask,deepest) && VGCountLevels(mask)==2 && deepest==5 && mask==17,
         "Missed levels do not inflate executed count");
   Check(!VGRegisterLevel(plan,0,mask,deepest) && !VGRegisterLevel(plan,10,mask,deepest) &&
         VGCountLevels(mask)==2 && mask==17 && deepest==5,
         "Invalid structural identities cannot change exposure count");

   // A selected structural index can exceed both the legacy ladder size
   // and the entry-count cap; excluded indices cannot count as exposure.
   plan.ladder.count=17; plan.start=15; plan.depth=15; plan.invalidation_index=0;
   plan.selected_mask=1 | (1<<9) | (1<<14);
   mask=0; deepest=0;
   Check(VGRegisterLevel(plan,1,mask,deepest) && VGRegisterLevel(plan,10,mask,deepest) &&
         VGCountLevels(mask)==2 && mask==513 && deepest==10,
         "Extended selected level above nine registers a distinct fill");
   Check(!VGRegisterLevel(plan,10,mask,deepest) && !VGRegisterLevel(plan,9,mask,deepest) &&
         !VGRegisterLevel(plan,16,mask,deepest) && !VGRegisterLevel(plan,18,mask,deepest) &&
         !VGRegisterLevel(plan,-1,mask,deepest) && VGCountLevels(mask)==2 && mask==513 && deepest==10,
         "Extended duplicate excluded and out-of-plan identities leave exposure unchanged");
   Check(VGRegisterLevel(plan,15,mask,deepest) && VGCountLevels(mask)==3 && mask==16897 && deepest==15,
         "Extended sparse execution count remains distinct from structural depth");
  }

// --- Durable state and exit policy ---
void DurableStateScenarios()
  {
   VGBasketRecord r;
   ZeroMemory(r);
   r.schema=8; r.phase=VG_FLAT; r.trail_reached=-1;
   Check(VGValidateBasketRecord(r),"Empty durable state is valid");
   r.phase=VG_ACTIVE; r.identity=123;
   r.plan.direction=VG_BUY; r.plan.start=6; r.plan.depth=6;
   r.plan.invalidation_index=0; r.plan.ladder.count=9;
   for(int i=0;i<9;i++) r.plan.ladder.prices[i]=60.0+5.0*i;
   r.recovery_offset=2; r.trailing_offset=1; r.fixed_tp_max=2; r.base_lot=0.01;
   r.executed=2; r.deepest=5; r.reached=5; r.filled_mask=17;
   r.member_count=2; r.ids[0]=10; r.ids[1]=20;
   r.levels[0]=1; r.levels[1]=5; r.volumes[0]=0.01; r.volumes[1]=0.03;
   Check(VGValidateBasketRecord(r),"Recovered basket preserves frozen structure and skipped levels");
   r.ids[1]=10;
   Check(!VGValidateBasketRecord(r),"Duplicate position identifiers reject persisted state");
   r.ids[1]=20; r.executed=5;
   Check(!VGValidateBasketRecord(r),"Structural depth cannot masquerade as executed count");
   r.executed=2; r.plan.invalidation_index=2;
   Check(!VGValidateBasketRecord(r),"Recovery rejects invalidation inside planned entry range");
   r.plan.invalidation_index=0; r.pending_level=6;
   Check(!VGValidateBasketRecord(r),"Pending intent without durable time is invalid");
   r.pending_time=D'2026.11.23 10:00:00';
   Check(VGValidateBasketRecord(r),"Durable pending addition does not consume a level");
   Check(!VGCloseResolved(false,false,0.10,0.06,0.0,true,TRADE_RETCODE_TIMEOUT),
         "Unknown partial close cannot be blindly retried");
   Check(VGCloseResolved(true,true,0.10,0.06,0.04,true,TRADE_RETCODE_DONE_PARTIAL),
         "Terminal partial close with actual volume reconciles remaining exposure");
   Check(!VGCloseResolved(true,false,0.10,0.0,0.10,true,TRADE_RETCODE_PLACED),
         "Working close order blocks next exposure despite absent position");
   Check(VGCloseResolved(false,false,0.10,0.0,0.0,true,TRADE_RETCODE_TIMEOUT) &&
         !VGCloseResolved(false,false,0.10,0.0,0.0,false,TRADE_RETCODE_TIMEOUT),
         "Unknown full close requires deal evidence");
  }

void ExitPolicyStateScenarios()
  {
   VGConfig c;
   ZeroMemory(c);
   c.macro_tf=PERIOD_D1; c.pivot_tf=PERIOD_H1; c.micro_tf=PERIOD_M3;
   c.pivot_type=Camarilla; c.entry_mode=BANDS; c.deviation=2.0;
   c.max_levels=6; c.recovery_offset=2; c.trailing_offset=1; c.invalidation_offset=1; c.magic=1; c.account_risk_percent=4.0;
   string reason;
   c.exit_policy=STRUCTURAL; c.profit_lock_percent=0.0;
   Check(VGValidateConfig(c,reason),"Structural ignores inactive lock percent");
   c.exit_policy=ADAPTIVE;
   Check(!VGValidateConfig(c,reason),"Adaptive rejects zero lock percent");
   c.profit_lock_percent=100.0;
   Check(!VGValidateConfig(c,reason),"Adaptive rejects 100 percent lock");
   c.profit_lock_percent=50.0;
   Check(VGValidateConfig(c,reason),"Adaptive accepts interior lock percent");
   VGBasketRecordV4 old;
   ZeroMemory(old);
   old.schema=4; old.phase=VG_ACTIVE; old.identity=123;
   old.plan.direction=VG_BUY; old.plan.start=2; old.plan.depth=2;
   old.plan.invalidation_index=0; old.plan.ladder.count=4;
   for(int i=0;i<4;i++) old.plan.ladder.prices[i]=90.0+5.0*i;
   old.base_lot=0.01; old.fixed_tp_max=2; old.recovery_offset=2; old.trailing_offset=1;
   old.executed=1; old.deepest=1; old.reached=1; old.filled_mask=1; old.member_count=1;
   old.ids[0]=1234; old.volumes[0]=0.01; old.levels[0]=1;
   old.trailing_armed=true; old.trail_stop=100.0; old.trail_reached=1;
   old.sl_pending_ticket=1234; old.sl_pending_stop=100.0;
   VGBasketRecord migrated;
   Check(VGMigrateBasketV4(old,migrated) && migrated.schema==8 && migrated.exit_policy==STRUCTURAL &&
         migrated.identity==123 && migrated.ids[0]==1234 && migrated.volumes[0]==0.01 &&
         migrated.trailing_armed && migrated.trail_stop==100.0 && migrated.sl_pending_ticket==1234 &&
         migrated.sl_pending_stop==100.0 && !migrated.profit_active,
         "Legacy state preserves identity, exposure, stop and pending modification");
   old.schema=3;
   Check(!VGMigrateBasketV4(old,migrated),"Unsupported legacy schema cannot migrate");
   old.schema=4;
   VGMigrateBasketV4(old,migrated);
   migrated.exit_policy=ADAPTIVE; migrated.profit_active=true;
   migrated.activation_ms=123456; migrated.activation_route=VG_ACT_STRUCTURE; migrated.profit_peak=50.0;
   Check(VGValidateBasketRecord(migrated),"Adaptive durable phase retains activated stop and peak");
   migrated.profit_active=false;
   Check(!VGValidateBasketRecord(migrated),"Inconsistent adaptive state cannot resume accumulation");
  }

// --- Research export scenarios ---
void ResearchScenarios()
  {
   VGPlan plan; ZeroMemory(plan);
   plan.depth=6; plan.selected_mask=33; // First and sixth real levels.
   Check(VGRClosedPlanFields(plan,6,2)==
         "planned=6;reached=6;filled=2;fill_ratio=0.3333333333;planned_depth=6;planned_entries=2;selected_fill_ratio=1.0000000000",
         "Research sparse close preserves depth and counts selected fills");
   Check(VGRClosedPlanFields(plan,3,1)==
         "planned=6;reached=3;filled=1;fill_ratio=0.1666666667;planned_depth=6;planned_entries=2;selected_fill_ratio=0.5000000000",
         "Research structural pressure differs from selected fill ratio");
   plan.depth=3; plan.selected_mask=0;
   Check(VGRClosedPlanFields(plan,2,2)==
         "planned=3;reached=2;filled=2;fill_ratio=0.6666666667;planned_depth=3;planned_entries=3;selected_fill_ratio=0.6666666667",
         "Research contiguous legacy close retains the old denominator");
   VGRExcursion x;
   ZeroMemory(x);
   VGRObserveNet(x,1000,true,-5.0);
   VGRObserveNet(x,2000,true,3.0);
   VGRObserveNet(x,3000,true,8.0);
   Check(x.valid && x.minimum==-5.0 && x.maximum==8.0 && x.first_be==2000 &&
         x.underwater==1000,"Research net excursions and underwater timing");
   VGRObserveNet(x,4000,false,0.0);
   VGRObserveNet(x,5000,true,-2.0);
   Check(x.unknown==2000 && x.underwater==1000 && x.maximum==8.0,
         "Missing net samples are not treated as profit or known time");
   VGRPost p;
   ZeroMemory(p);
   p.start=1000; p.direction=VG_BUY; p.reference=100.0; p.boundary=95.0;
   VGRPostObserve(p,2000,104.0);
   VGRPostObserve(p,3000,94.0);
   VGRPostObserve(p,4000,110.0);
   Check(p.best==10.0 && p.worst==-6.0 && p.first_boundary==3000 &&
         p.best_before_boundary==4.0 && p.best_time==4000,
         "Post-exit favorable excursion after boundary is distinguished");
   VGRPostObserve(p,3601001,200.0);
   Check(p.best==10.0 && p.last==4000,"Post-exit horizon excludes later prices");
   ZeroMemory(p);
   p.start=1000; p.direction=VG_SELL; p.reference=100.0; p.boundary=105.0;
   VGRPostObserve(p,2000,96.0);
   VGRPostObserve(p,3000,106.0);
   VGRPostObserve(p,4000,90.0);
   Check(p.best==10.0 && p.worst==-6.0 && p.first_boundary==3000 &&
         p.best_before_boundary==4.0,"SELL post-exit excursion mirrors BUY");
  }

// --- Adaptive exit and shadow protection ---
class CVGTestExitProjection : public CVGExitProjection
  {
public:
   double origin,rate,charges;
   virtual bool Net(const double price,double &net)
     {
      net=(double)direction*(price-origin)*rate-charges;
      return VGValidNumber(net);
     }
  };

void MonetaryExitScenarios()
  {
   CVGTestExitProjection p;
   p.direction=VG_BUY; p.origin=100.0; p.rate=10.0; p.charges=2.0;
   VGExitMarket m;
   m.quote=110.0; m.tick_size=0.25; m.stops=0.25; m.freeze=0.0; m.time_ms=1000;
   VGExitState state;
   ZeroMemory(state); state.reached=-1;
   double stop;
   Check(VGExitMoneyStop(p,VG_BUY,m,95.0,state,49.0,false,stop) && MathAbs(stop-105.25)<1e-8,
         "BUY full monetary target rounds toward protection");
   p.direction=VG_SELL;
   m.quote=90.0;
   Check(VGExitMoneyStop(p,VG_SELL,m,105.0,state,49.0,false,stop) && MathAbs(stop-94.75)<1e-8,
         "SELL full monetary target mirrors BUY");
   p.direction=VG_BUY; m.quote=110.0; m.stops=6.0;
   Check(!VGExitMoneyStop(p,VG_BUY,m,95.0,state,49.0,false,stop),
         "Initial full floor cannot silently degrade");
   state.active=true; state.stop=102.0; state.peak=98.0;
   Check(VGExitMoneyStop(p,VG_BUY,m,95.0,state,49.0,true,stop) && MathAbs(stop-104.0)<1e-8,
         "Active floor advances to best feasible partial tick");
   state.stop=104.0;
   Check(!VGExitMoneyStop(p,VG_BUY,m,95.0,state,49.0,true,stop),
         "Infeasible improvement retains committed stop");
   VGPlan plan;
   ZeroMemory(plan); plan.direction=VG_BUY; plan.start=1; plan.depth=1;
   plan.invalidation_index=0; plan.ladder.count=4;
   plan.ladder.prices[0]=95.0; plan.ladder.prices[1]=100.0;
   plan.ladder.prices[2]=110.0; plan.ladder.prices[3]=120.0;
   ZeroMemory(state); state.reached=-1;
   m.stops=0.25;
   VGExitDecision d;
   VGAdaptiveExit(p,plan,1,1,2,1,true,50.0,m,state,d);
   Check(d.activated && d.next.active && d.next.peak==98.0 &&
         MathAbs(d.next.stop-105.25)<1e-8 && !d.fallback,
         "Shallow target activates full monetary protection at current peak");
   m.stops=6.0;
   VGAdaptiveExit(p,plan,1,1,2,1,true,50.0,m,state,d);
   Check(d.fallback && !d.next.active,"Reached profitable target falls back without initial stop");
   VGAdaptiveExit(p,plan,1,1,2,1,false,50.0,m,state,d);
   Check(d.fallback && !d.next.active,"Unknown costs retain shallow provisional TP");
  }

void HybridExitScenarios()
  {
   CVGTestExitProjection p;
   p.direction=VG_BUY; p.origin=100.0; p.rate=10.0; p.charges=0.0;
   VGPlan plan;
   ZeroMemory(plan);
   plan.direction=VG_BUY; plan.start=3; plan.depth=3;
   plan.invalidation_index=0; plan.ladder.count=6;
   for(int i=0;i<6;i++) plan.ladder.prices[i]=90.0+5.0*i;
   VGExitMarket m;
   m.quote=110.0; m.tick_size=0.25; m.stops=8.0; m.freeze=0.0; m.time_ms=1000;
   VGExitState prior;
   ZeroMemory(prior); prior.reached=-1;
   VGExitDecision d;
   VGAdaptiveExit(p,plan,3,3,2,2,true,50.0,m,prior,d);
   Check(d.activated && d.next.route==VG_ACT_STRUCTURE && d.next.stop==100.0 &&
         d.next.peak==100.0 && !d.fallback,
         "Valid structural BE wins over infeasible initial money and fallback");
   prior=d.next;
   VGAdaptiveExit(p,plan,3,3,2,2,true,50.0,m,prior,d);
   Check(d.advanced && d.next.stop==102.0 && d.next.peak==100.0,
         "Already active basket advances partially without resetting peak");
   prior=d.next; m.quote=120.0; m.stops=0.25;
   VGAdaptiveExit(p,plan,3,3,2,2,true,50.0,m,prior,d);
   Check(d.advanced && d.next.stop>=110.0 && d.next.peak==200.0,
         "Hybrid protection advances at new favorable high");
   prior=d.next; m.quote=115.0;
   VGAdaptiveExit(p,plan,3,3,2,2,true,50.0,m,prior,d);
   Check(d.next.stop>=prior.stop && d.next.peak==200.0 && !d.fallback,
         "Retracement never loosens protection or repeats activation");
   VGAdaptiveExit(p,plan,3,3,2,2,false,50.0,m,prior,d);
   Check(d.next.stop==prior.stop && d.next.peak==prior.peak && !d.advanced,
         "Unknown costs preserve committed protection and peak");
   // A shallow basket with only one favorable real pivot can still
   // advance monetarily beyond the outermost pivot, not invent extensions.
   plan.start=4; plan.depth=1;
   ZeroMemory(prior); prior.reached=-1; m.quote=120.0; m.stops=0.25;
   VGAdaptiveExit(p,plan,1,1,2,1,true,50.0,m,prior,d);
   Check(d.activated && d.next.stop==110.0,"Shallow activation with a single favorable reference");
   prior=d.next; m.quote=150.0;
   VGAdaptiveExit(p,plan,1,1,2,1,true,50.0,m,prior,d);
   Check(d.advanced && d.next.stop==125.0 && d.next.peak==500.0,
         "Monetary trailing continues beyond last real pivot");
   // Feasibility changes without a new high-water mark.
   prior=d.next; prior.stop=124.0; m.quote=150.0; m.stops=25.0;
   VGAdaptiveExit(p,plan,1,1,2,1,true,50.0,m,prior,d);
   Check(d.advanced && d.next.stop==125.0 && d.next.peak==500.0,
         "Unchanged peak can permit a newly feasible full stop");
   // SELL mirrored structural route and monetary advance.
   p.direction=VG_SELL; plan.direction=VG_SELL; plan.start=2; plan.depth=3;
   plan.invalidation_index=5;
   ZeroMemory(prior); prior.reached=-1;
   m.quote=90.0; m.stops=8.0;
   VGAdaptiveExit(p,plan,3,3,2,2,true,50.0,m,prior,d);
   Check(d.activated && d.next.route==VG_ACT_STRUCTURE && d.next.stop==100.0 && !d.fallback,
         "SELL structural activation takes priority over infeasible monetary floor");
  }

void ShadowExitScenarios()
  {
   CVGTestExitProjection p;
   p.direction=VG_BUY; p.origin=100.0; p.rate=10.0; p.charges=0.0;
   VGPlan plan; ZeroMemory(plan);
   plan.direction=VG_BUY; plan.start=1; plan.depth=1; plan.invalidation_index=0;
   plan.ladder.count=4; plan.ladder.prices[0]=95.0; plan.ladder.prices[1]=100.0;
   plan.ladder.prices[2]=110.0; plan.ladder.prices[3]=120.0;
   VGExitMarket m; m.quote=110.0; m.tick_size=0.25; m.stops=0.25; m.freeze=0.0; m.time_ms=1000;
   VGShadowPolicy original,adaptive,loose;
   VGShadowInit(original,-1); VGShadowInit(adaptive,-1); VGShadowInit(loose,-1);
   VGShadowStep(p,plan,1,1,2,1,0.0,true,0,1000,10000,m,original);
   VGShadowStep(p,plan,1,1,2,1,0.0,true,2,1000,10000,m,adaptive);
   VGShadowStep(p,plan,1,1,2,1,0.0,true,1,1000,10000,m,loose);
   Check(original.status==VG_SHADOW_EXIT && original.net==100.0 && original.reason==VG_SHADOW_TP &&
         adaptive.status==VG_SHADOW_OPEN && adaptive.protection.stop==105.0,
         "Conditional original exits while adaptive keeps independent exposure");
   m.quote=104.0; m.time_ms=2000;
   VGShadowStep(p,plan,1,1,2,1,0.0,true,2,1000,10000,m,adaptive);
   VGShadowStep(p,plan,1,1,2,1,0.0,true,1,1000,10000,m,loose);
   Check(adaptive.status==VG_SHADOW_EXIT && adaptive.reason==VG_SHADOW_STOP && adaptive.net==40.0 &&
         loose.status==VG_SHADOW_OPEN && original.net==100.0,
         "Shadow gap uses observed quote and independent policies");
   m.quote=120.0; m.time_ms=11001;
   VGShadowStep(p,plan,1,1,2,1,0.0,true,1,1000,10000,m,loose);
   Check(loose.status==VG_SHADOW_CENSORED && loose.reason==VG_SHADOW_HORIZON &&
         loose.last==2000 && loose.net==40.0,"Beyond-horizon prices cannot alter last observed mark");
   Check(VGShadowHorizon(PERIOD_H1)==7200000 && VGShadowHorizon(PERIOD_H4)==28800000 &&
         VGShadowHorizon(PERIOD_D1)==86400000,"Shadow horizon scales with frozen pivot period and cap");
   Check(VGShadowRollover(86399000,86400000) && !VGShadowRollover(1000,2000),
         "Broker date boundary flags possible unmodeled rollover");
   p.direction=VG_SELL; plan.direction=VG_SELL; plan.start=2; plan.invalidation_index=3;
   plan.ladder.prices[0]=80.0; plan.ladder.prices[1]=90.0; plan.ladder.prices[2]=100.0; plan.ladder.prices[3]=105.0;
   VGShadowInit(adaptive,-1);
   m.quote=90.0; m.time_ms=1000;
   VGShadowStep(p,plan,1,1,2,1,0.0,true,2,1000,10000,m,adaptive);
   m.quote=96.0; m.time_ms=2000;
   VGShadowStep(p,plan,1,1,2,1,0.0,true,2,1000,10000,m,adaptive);
   Check(adaptive.status==VG_SHADOW_EXIT && adaptive.net==40.0 && adaptive.reason==VG_SHADOW_STOP,
         "SELL shadow uses the supplied executable Ask path");
   VGShadowInit(adaptive,-1);
   m.quote=90.0; m.time_ms=1000;
   VGShadowStep(p,plan,1,1,2,1,0.0,true,2,1000,1000,m,adaptive);
   m.quote=96.0; m.time_ms=2000;
   VGShadowStep(p,plan,1,1,2,1,0.0,true,2,1000,1000,m,adaptive);
   Check(adaptive.status==VG_SHADOW_EXIT && adaptive.last==2000 && adaptive.net==40.0,
         "Observed exit exactly at horizon precedes censoring");
   VGShadowInit(adaptive,-1);
   p.rate=EMPTY_VALUE; m.quote=90.0; m.time_ms=1000;
   VGShadowStep(p,plan,1,1,2,1,0.0,true,2,1000,10000,m,adaptive);
   Check(adaptive.status==VG_SHADOW_CENSORED && adaptive.reason==VG_SHADOW_PROJECTION &&
         !adaptive.observed,"Unavailable shadow projection cannot invent an exit");

   // Two observed fills at selected L1/L4 remain two fills for the original
   // comparator. The ADAPTIVE_17 alternatives use the real full-floor rule.
   p.direction=VG_BUY; p.origin=100.0; p.rate=10.0;
   ZeroMemory(plan); plan.direction=VG_BUY; plan.start=4; plan.depth=4;
   plan.selected_mask=9; plan.invalidation_index=0; plan.ladder.count=7;
   for(int i=0;i<7;i++) plan.ladder.prices[i]=80.0+10.0*i;
   VGShadowInit(original,-1); VGShadowInit(adaptive,-1);
   m.quote=110.0; m.time_ms=1000; m.stops=0.25;
   VGShadowStep(p,plan,4,2,2,1,0.0,true,0,1000,10000,m,original,ADAPTIVE_17);
   VGShadowStep(p,plan,4,2,2,1,0.0,true,2,1000,10000,m,adaptive,ADAPTIVE_17);
   Check(original.status==VG_SHADOW_EXIT && original.reason==VG_SHADOW_TP && original.net==100.0 &&
         adaptive.status==VG_SHADOW_OPEN && adaptive.protection.stop==105.0,
         "ADAPTIVE_17 sparse Shadow preserves conditional original count and real target");
   // At 130, the 50% floor is 150 net (115). A 20-price broker distance
   // permits only 110, so the existing 105 stop must stay committed.
   m.quote=130.0; m.time_ms=2000; m.stops=20.0;
   VGShadowStep(p,plan,4,2,2,1,0.0,true,2,1000,10000,m,adaptive,ADAPTIVE_17);
   Check(adaptive.status==VG_SHADOW_OPEN && adaptive.protection.stop==105.0 &&
         adaptive.protection.peak==300.0 && adaptive.shortfall==100.0,
         "ADAPTIVE_17 Shadow never partially advances an infeasible full monetary floor");
   m.quote=160.0; m.time_ms=11001;
   VGShadowStep(p,plan,4,2,2,1,0.0,true,2,1000,10000,m,adaptive,ADAPTIVE_17);
   Check(adaptive.status==VG_SHADOW_CENSORED && adaptive.reason==VG_SHADOW_HORIZON &&
         adaptive.last==2000 && adaptive.net==300.0 && adaptive.peak==300.0,
         "ADAPTIVE_17 Shadow horizon retains observed mark without inventing an exit");
  }

// --- Execution and reconciliation ---
void ExecutionScenarios()
  {
   VGExposure legs[3];
   for(int i=0;i<3;i++) { ZeroMemory(legs[i]); legs[i].ticket=(ulong)(10+i); }
   legs[0].identifier=30; legs[0].volume=0.01; legs[0].stop=95.0;
   legs[1].identifier=20; legs[1].volume=0.03; legs[1].stop=95.0;
   legs[2].identifier=10; legs[2].volume=0.03; legs[2].stop=105.0;
   Check(VGExecutionMember(legs,3,false,VG_BUY,0.0,0.0)==2,
         "Close largest exposure first, stable identity breaks ties");
   Check(VGExecutionMember(legs,3,true,VG_BUY,105.0,0.001)==1,
         "Synchronize largest unprotected BUY exposure first");
   legs[2].stop=95.0; legs[1].stop=106.0; legs[0].stop=94.0;
   Check(VGExecutionMember(legs,3,true,VG_SELL,95.0,0.001)==1,
         "SELL synchronization skips equally or better protected members");
   legs[1].stop=95.0;
   Check(VGExecutionMember(legs,3,true,VG_SELL,95.0,0.001)==-1,
         "Already protected members require no additional modification");
   Check(VGExecutionCloseProgress(true,TRADE_RETCODE_DONE,true,false,0.07,0.04),
         "Resolved close and decreased exposure permit immediate next member");
   Check(!VGExecutionCloseProgress(true,TRADE_RETCODE_DONE,true,false,0.07,0.07) &&
         !VGExecutionCloseProgress(true,TRADE_RETCODE_DONE,false,false,0.07,0.04),
         "DONE without reconciled progress does not permit another close");
   Check(!VGExecutionCloseProgress(true,TRADE_RETCODE_DONE,true,true,0.07,0.04) &&
         !VGExecutionCloseProgress(true,TRADE_RETCODE_DONE_PARTIAL,true,false,0.07,0.05),
         "Pending or partial close stops the current burst");
   Check(!VGExecutionCloseProgress(false,TRADE_RETCODE_TIMEOUT,true,false,0.07,0.04) &&
         !VGExecutionCloseProgress(true,TRADE_RETCODE_TOO_MANY_REQUESTS,true,false,0.07,0.04),
         "Unknown or rejected close stops the current burst");
   Check(VGExecutionSLProgress(true,TRADE_RETCODE_DONE,true) &&
         VGExecutionSLProgress(true,TRADE_RETCODE_NO_CHANGES,true),
         "Actual server readback authorizes next SL modification");
   Check(!VGExecutionSLProgress(true,TRADE_RETCODE_DONE,false) &&
         !VGExecutionSLProgress(true,TRADE_RETCODE_NO_CHANGES,false) &&
         !VGExecutionSLProgress(false,TRADE_RETCODE_TIMEOUT,true) &&
         !VGExecutionSLProgress(true,TRADE_RETCODE_INVALID_STOPS,true),
         "Unconfirmed or rejected SL cannot advance the burst");
  }

// --- Risk policy and planning ---
void RiskPolicyScenarios()
  {
   double b;
   Check(VGRiskBudget(1000.0,2.0,0.0,b) && b==20.0,"Normalized budget uses initiation equity");
   Check(VGRiskBudget(1000.0,4.0,15.0,b) && b==15.0,"Absolute cap constrains normalized budget");
   Check(!VGRiskBudget(0.0,2.0,0.0,b) && !VGRiskBudget(1000.0,100.0,0.0,b) &&
         !VGRiskBudget(1000.0,EMPTY_VALUE,0.0,b),"Invalid equity or percent cannot authorize risk");
   VGBasketRecordV5 old; ZeroMemory(old);
   old.schema=5; old.phase=VG_FLAT; old.exit_policy=ADAPTIVE; old.profit_lock_percent=25.0;
   VGBasketRecord out;
   Check(VGMigrateBasketV5(old,out) && out.schema==8 && out.planning_policy==LEGACY_PLAN &&
         out.exit_policy==ADAPTIVE && out.profit_lock_percent==25.0 &&
         !out.initial_risk_known && out.risk_budget==0.0,"V5 migration preserves exit and does not invent normalized history");
   old.schema=4;
   Check(!VGMigrateBasketV5(old,out),"Incorrect binary version rejected");
   old.schema=5; old.phase=VG_ACTIVE; old.identity=456;
   old.plan.direction=VG_BUY; old.plan.start=2; old.plan.depth=2;
   old.plan.invalidation_index=0; old.plan.ladder.count=4;
   for(int i=0;i<4;i++) old.plan.ladder.prices[i]=90.0+5.0*i;
   old.base_lot=0.01; old.fixed_tp_max=2; old.recovery_offset=2; old.trailing_offset=1;
   old.executed=1; old.deepest=1; old.reached=1; old.filled_mask=1; old.member_count=1;
   old.ids[0]=1234; old.volumes[0]=0.01; old.levels[0]=1;
   old.loss_cap=15.0; old.profit_active=true; old.activation_route=VG_ACT_MONEY;
   old.activation_ms=1000; old.profit_peak=40.0; old.trailing_armed=true; old.trail_stop=100.0;
   old.sl_pending_ticket=1234; old.sl_pending_stop=100.0;
   Check(VGMigrateBasketV5(old,out) && out.original_cap==15.0 && out.loss_cap==15.0 &&
         out.profit_active && out.profit_peak==40.0 && out.sl_pending_ticket==1234 &&
         out.sl_pending_stop==100.0 && !out.initial_risk_known,
         "Active V5 migration preserves actual adaptive protection and cap");
   out.planning_policy=RISK_NORMALIZED; out.requested_policy=RISK_NORMALIZED; out.initiation_equity=1000.0; out.risk_percent=2.0;
   out.risk_budget=15.0; out.structural_max=2; out.initial_risk=12.0; out.initial_risk_known=true;
   Check(VGValidateBasketRecord(out),"Normalized durable state preserves capped budget and initial risk");
   out.risk_budget=20.0;
   Check(!VGValidateBasketRecord(out),"Inconsistent persisted budget cannot authorize exposure");
  }

class CVGTestPlanningMarket : public CVGPlanningMarket
  {
public:
   virtual bool Profit(const VG_DIRECTION dir,const double lots,const double entry,const double price,double &net)
     { net=(double)dir*(price-entry)*lots*100.0; return VGValidNumber(net); }
   virtual bool Margin(const VG_DIRECTION dir,const double lots,const double entry,double &value)
     { value=lots*100.0; return true; }
   virtual bool Stop(const VG_DIRECTION dir,const MqlTick &tick,const double price)
     { return (dir==VG_BUY ? tick.bid-price : price-tick.ask)>=1.0; }
   virtual bool Filling() { return true; }
  };

// Independent rational-reference expectations, compared at the public
// plan builder/evaluator/search seams with the same synthetic market inputs.
bool OracleMetricsMatch(const VGPlanResult &actual,const int paths,const double loss,const double margin,
                        const double peak,const double nsc,const double nrd,const double rbr,const double ase,const double next)
  {
   return actual.status==VG_PLAN_FEASIBLE && actual.complete && actual.geometry_metrics_complete &&
          actual.expected==paths && actual.visited==paths && actual.valued==paths &&
          MathAbs(actual.loss-loss)<1e-8 && MathAbs(actual.margin-margin)<1e-8 &&
          MathAbs(actual.peak_lots-peak)<1e-8 && MathAbs(actual.nsc-nsc)<1e-8 &&
          MathAbs(actual.nrd-nrd)<1e-8 && MathAbs(actual.rbr-rbr)<1e-8 && MathAbs(actual.next_volume-next)<1e-8 &&
          (ase==EMPTY_VALUE ? actual.ase==EMPTY_VALUE : VGValidNumber(actual.ase) && MathAbs(actual.ase-ase)<1e-8);
  }

bool OracleMaskMatches(CVGPlanningMarket &market,const VGPlanningContext &context,const VGExtendedLadder &ladder,
                       const VGEntrySignal &signal,const VGConfig &config,const double budget,
                       const VGPlanResult &frontier[],const int mask,const int status,const bool expected_frontier,
                       const int paths,const double loss,const double margin,const double peak,const double nsc,
                       const double nrd,const double rbr,const double ase,const double next)
  {
   int found=-1;
   for(int i=0;i<ArraySize(frontier);i++) if(VGPlanMask(frontier[i].plan)==mask)
     { if(found>=0) return false; found=i; }
   if((found>=0)!=expected_frontier) return false;
   VGPlan plan;
   const bool built=VGBuildExtendedPlan(ladder,signal,config,mask,plan);
   if(status==0) return !built;
   if(!built || VGPlanMask(plan)!=mask) return false;
   VGPlanResult actual;
   const bool feasible=VGEvaluatePlan(market,context,plan,1,budget,true,actual);
   if(status==2) return !feasible && (actual.status==VG_PLAN_BUDGET || actual.status==VG_PLAN_CONSTRAINT);
   return feasible && OracleMetricsMatch(actual,paths,loss,margin,peak,nsc,nrd,rbr,ase,next) &&
          (found<0 || OracleMetricsMatch(frontier[found],paths,loss,margin,peak,nsc,nrd,rbr,ase,next));
  }

#include "PlannerOracleVectors.mqh"

void PlanningScenarios()
  {
   CVGTestPlanningMarket market;
   VGPlanningContext c; ZeroMemory(c);
   c.base=0.01; c.minimum=0.01; c.maximum=1.0; c.step=0.01;
   c.tick.ask=100.0; c.tick.bid=99.0; c.free_margin=1000.0; c.ledger_known=true;
   c.fixed_max=2; c.recovery_offset=2; c.tick_size=1.0;
   VGConfig cfg; ZeroMemory(cfg); cfg.max_levels=2; cfg.fixed_tp_max=2;
   cfg.recovery_offset=2; cfg.invalidation_offset=1;
   VGPivotLadder ladder; VGClearLadder(ladder); ladder.count=5;
   for(int i=0;i<5;i++) ladder.prices[i]=80.0+10.0*i;
   VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=2; signal.pivot=100.0;
   VGPlanResult all[VG_MAX_PIVOTS],selected; int depth;
   Check(VGSelectRiskPlan(market,c,ladder,signal,cfg,20.0,false,all,selected,depth) &&
         depth==2 && selected.plan.depth==1 && MathAbs(selected.loss-10.0)<1e-8 &&
         all[1].status==VG_PLAN_BUDGET,"Budget selects shallower real structural candidate");
   Check(VGSelectRiskPlan(market,c,ladder,signal,cfg,30.0,false,all,selected,depth) &&
         selected.plan.depth==2 && selected.visited==2 && selected.complete &&
         MathAbs(selected.loss-30.0)<1e-8,"Exact budget allows complete two-level envelope");
   Check(!VGSelectRiskPlan(market,c,ladder,signal,cfg,9.0,false,all,selected,depth),
         "No candidate fits a budget smaller than minimum exposure");
   signal.direction=VG_SELL; c.tick.bid=100.0; c.tick.ask=101.0;
   Check(VGSelectRiskPlan(market,c,ladder,signal,cfg,30.0,false,all,selected,depth) &&
         selected.plan.depth==2 && MathAbs(selected.loss-30.0)<1e-8,"SELL mirrors BUY envelope");
   signal.direction=VG_BUY; c.tick.ask=100.0; c.tick.bid=99.0;
   VGSelectRiskPlan(market,c,ladder,signal,cfg,0.0,true,all,selected,depth);
   Check(VGCounterfactualDepth(all,20.0)==1 && VGCounterfactualDepth(all,30.0)==2,
         "Complete counterfactual coverage classifies both budgets without a pruned maximum");
   Check(all[0].rbr_count==1 && MathAbs(all[0].rbr-1.0/9.0)<1e-8,
         "Recovery burden uses executable closing quote and real invalidation");
   c.free_margin=5.0;
   Check(!VGSelectRiskPlan(market,c,ladder,signal,cfg,100.0,false,all,selected,depth),
         "Funding can reject a risk-affordable candidate");
   c.free_margin=1000.0;
   signal.direction=VG_BUY; c.tick.ask=100.0; c.tick.bid=99.0;
   VGPlan p; VGBuildPlan(ladder,signal,cfg,p);
   c.live_count=1; c.executed=1; c.live[0].price=100.0; c.live[0].volume=0.01;
   c.tick.ask=90.0; c.tick.bid=89.0; c.account_volume=0.01;
   Check(VGEvaluatePlan(market,c,p,2,30.0,false,selected) && selected.visited==1 &&
         MathAbs(selected.loss-30.0)<1e-8 && MathAbs(selected.next_volume-0.01)<1e-9,
         "Remaining suffix uses actual first fill and executable next quote");
   c.live[0].price=105.0;
   Check(!VGEvaluatePlan(market,c,p,2,20.0,false,selected) &&
         selected.reason=="EXPOSURE_RISK_OVERRUN","Existing overrun blocks new exposure before scenario expansion");
   c.live_count=0; c.executed=0; c.ledger_known=false;
   Check(!VGSelectRiskPlan(market,c,ladder,signal,cfg,100.0,false,all,selected,depth),
         "Unknown ledger cannot authorize exposure");
   c.ledger_known=true; c.account_volume=0.0; c.tick.ask=100.0; c.tick.bid=99.0;
   cfg.max_levels=4; ladder.count=7;
   for(int i=0;i<7;i++) ladder.prices[i]=60.0+10.0*i;
   signal.pivot_index=4; signal.pivot=100.0;
   Check(VGSelectRiskPlan(market,c,ladder,signal,cfg,100.0,false,all,selected,depth) &&
         selected.plan.depth==4 && selected.visited==8 && selected.valued==8 &&
         MathAbs(selected.loss-100.0)<1e-8,"All eight increasing prefixes and skipped paths are evaluated at depth four");
   c.cost=50.0;
   Check(VGSelectRiskPlan(market,c,ladder,signal,cfg,10.5,false,all,selected,depth)==false,
         "Nonzero prospective entry and exit costs can reject minimum exposure");
  }

// --- Frozen geometry and historical migration ---
void FrozenGeometryScenarios()
  {
   VGPivotLadder ladder; VGClearLadder(ladder); ladder.count=9;
   for(int i=0;i<9;i++) ladder.prices[i]=60.0+5.0*i;
   VGConfig cfg; ZeroMemory(cfg); cfg.max_levels=3; cfg.fixed_tp_max=2;
   cfg.recovery_offset=2; cfg.invalidation_offset=1;
   VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY;
   signal.pivot_index=6; signal.pivot=90.0;
   VGPlan p;
   Check(VGBuildGeometry(ladder,signal,cfg,21,p) && p.depth==5 &&
         VGPlannedCount(p)==3 && VGInvalidation(p)==65.0,
         "Sparse BUY geometry P1 P3 P5 has three entries and original P6 invalidation");
   Check(!VGLevelSelected(p,2) && VGLevelSelected(p,3) && !VGLevelSelected(p,4) &&
         VGRecoveryIndex(p,5,2)==4,"Excluded pivots remain structural recovery references");
   Check(VGReachedDepth(p,75.0)==4 && VGSelectCrossedAddition(p,1,90.0,75.0)==3,
         "Pressure reaches excluded P4 but crossing chooses selected P3");
   Check(VGSelectCrossedAddition(p,1,90.0,70.0)==5 &&
         VGSelectCrossedAddition(p,5,70.0,85.0)==0,"Gap chooses deepest selected entry and retires shallower levels");
   Check(!VGBuildGeometry(ladder,signal,cfg,20,p),"Geometry missing initial entry rejected");
   Check(!VGBuildGeometry(ladder,signal,cfg,15,p),"Geometry exceeding selected count rejected");
   signal.direction=VG_SELL; signal.pivot_index=2; signal.pivot=70.0;
   Check(VGBuildGeometry(ladder,signal,cfg,21,p) && VGInvalidation(p)==95.0 &&
         VGReachedDepth(p,85.0)==4 && VGSelectCrossedAddition(p,1,70.0,90.0)==5,
         "Sparse SELL geometry mirrors BUY");
   VGBasketRecordV6 old; ZeroMemory(old);
   old.schema=6; old.phase=VG_ACTIVE; old.identity=7;
   old.plan.ladder.period=ladder.period; old.plan.ladder.source=ladder.source; old.plan.ladder.count=ladder.count;
   for(int i=0;i<VG_LEGACY_MAX_PIVOTS;i++) old.plan.ladder.prices[i]=ladder.prices[i];
   old.plan.direction=VG_BUY; old.plan.start=6;
   old.plan.depth=3; old.plan.invalidation_index=3;
   old.base_lot=0.01; old.fixed_tp_max=2; old.recovery_offset=2; old.trailing_offset=1;
   old.trail_reached=-1; old.executed=1; old.deepest=1; old.reached=1;
   old.filled_mask=1; old.member_count=1; old.ids[0]=42; old.levels[0]=1; old.volumes[0]=0.01;
   old.planning_policy=RISK_NORMALIZED; old.initiation_equity=1000.0; old.risk_percent=2.0;
   old.loss_cap=20.0; old.risk_budget=20.0; old.initial_risk=15.0;
   old.initial_risk_known=true; old.structural_max=3;
   VGBasketRecord migrated;
   Check(VGMigrateBasketV6(old,migrated) && migrated.schema==8 &&
         migrated.requested_policy==RISK_NORMALIZED && VGPlanMask(migrated.plan)==7 &&
         migrated.risk_budget==20.0 && !migrated.geometry_metrics_known && migrated.ids[0]==42,
         "V6 migration retains contiguous selection and normalized budget without invented metrics");

   migrated.plan.selected_mask=5;
   Check(!VGValidateBasketRecord(migrated),"Original policy rejects sparse persisted geometry");
   migrated.planning_policy=RECOVERY_EFFICIENT; migrated.requested_policy=RECOVERY_EFFICIENT;
   migrated.geometry_rule=SPACING_FIRST; migrated.prefer_multi_entry=true;
   migrated.geometry_entry_cap=2; migrated.geometry_invalidation_offset=1;
   migrated.volatility_ready=true; migrated.geometry_metrics_known=true; migrated.planning_sigma=5.0;
   migrated.geometry_rbr=0.5; migrated.geometry_nrd=1.0; migrated.geometry_nsc=2.0;
   migrated.geometry_ase=0.6931471805599453; migrated.geometry_peak_lots=0.02;
   Check(VGValidateBasketRecord(migrated),"Schema 8 retains a valid migrated sparse active geometry and its frozen diagnostics");
   migrated.pending_level=2; migrated.pending_time=D'2026.11.23 10:00:00';
   Check(!VGValidateBasketRecord(migrated),"Excluded persisted entry intent cannot authorize exposure");
   migrated.pending_level=3;
   Check(VGValidateBasketRecord(migrated),"Selected persisted entry intent retains its original index");
   migrated.geometry_invalidation_offset=2;
   Check(!VGValidateBasketRecord(migrated),"Persisted geometry rejects an inconsistent frozen invalidation offset");
   migrated.geometry_invalidation_offset=1; migrated.geometry_entry_cap=1;
   Check(!VGValidateBasketRecord(migrated),"Persisted geometry rejects selection beyond the frozen entry cap");
  }

// --- Geometry feasibility and recovery metrics ---
void GeometryFeasibilityScenarios()
  {
   CVGTestPlanningMarket market;
   VGPlanningContext c; ZeroMemory(c);
   c.base=0.01; c.minimum=0.01; c.maximum=1.0; c.step=0.01;
   c.tick.ask=100.0; c.tick.bid=99.0; c.free_margin=1000.0; c.ledger_known=true;
   c.fixed_max=2; c.recovery_offset=2; c.tick_size=1.0; c.geometry_sigma=5.0;
   VGConfig cfg; ZeroMemory(cfg); cfg.max_levels=2; cfg.fixed_tp_max=2;
   cfg.recovery_offset=2; cfg.invalidation_offset=1;
   VGPivotLadder ladder; VGClearLadder(ladder); ladder.count=7;
   for(int i=0;i<7;i++) ladder.prices[i]=60.0+10.0*i;
   VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100.0;
   VGPlan p; VGPlanResult result;
   Check(VGBuildGeometry(ladder,signal,cfg,5,p) &&
         VGEvaluatePlan(market,c,p,1,50.0,true,result) &&
         result.complete && result.expected==2 && result.visited==2 && MathAbs(result.loss-40.0)<1e-8,
         "Sparse P1 P3 envelope values only selected fill paths at real P4 invalidation");
   Check(result.geometry_metrics_complete && MathAbs(result.rbr-11.0/9.0)<1e-8 &&
         MathAbs(result.nrd-2.2)<1e-8 && result.coverage==20.0 && result.nsc==4.0 &&
         MathAbs(result.ase-1.3862943611198906)<1e-8 && MathAbs(result.peak_lots-0.02)<1e-8,
         "Sparse recovery and spacing metrics use executable quote, real boundary and frozen sigma");
   Check(!VGEvaluatePlan(market,c,p,1,39.0,true,result),"Sparse candidate cannot exceed frozen budget");
   Check(VGBuildGeometry(ladder,signal,cfg,1,p) && VGEvaluatePlan(market,c,p,1,50.0,true,result) &&
         result.geometry_metrics_complete && result.nsc==0.0 && result.ase==EMPTY_VALUE,
         "Single entry is comparable without an invented ASE");
   VGPlanResult candidates[VG_MAX_GEOMETRIES]; int depth;
   const int count=VGEvaluateGeometries(market,c,ladder,signal,cfg,100.0,candidates,depth);
   Check(count==4 && depth==4,"Two selected entries can span four structural levels");
   c.geometry_sigma=0.0;
   Check(VGEvaluatePlan(market,c,p,1,50.0,true,result) && !result.geometry_metrics_complete,
         "Financial feasibility remains distinct from unavailable geometry diagnostics");
   c.geometry_sigma=5.0; VGBuildGeometry(ladder,signal,cfg,5,p);
   c.live_count=1; c.executed=1; c.live[0].price=100.0; c.live[0].volume=0.01;
   c.tick.ask=80.0; c.tick.bid=79.0; c.account_volume=0.01;
   Check(!VGEvaluatePlan(market,c,p,2,50.0,false,result),
         "Excluded structural index cannot be revalidated as an addition");
   Check(VGEvaluatePlan(market,c,p,3,50.0,false,result) && result.expected==1 &&
         MathAbs(result.loss-40.0)<1e-8,
         "Remaining sparse geometry revalidates actual exposure without excluded fills");
  }

// --- Recovery-efficient selection and volatility readiness ---
void GeometrySelectionScenarios()
  {
   VGPivotLadder ladder; VGClearLadder(ladder); ladder.count=9;
   for(int i=0;i<9;i++) ladder.prices[i]=60.0+5.0*i;
   VGConfig cfg; ZeroMemory(cfg); cfg.max_levels=6; cfg.fixed_tp_max=2;
   cfg.recovery_offset=2; cfg.invalidation_offset=1;
   VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY;
   signal.pivot_index=6; signal.pivot=90.0;
   VGPlanResult a[3];
   for(int i=0;i<3;i++)
     {
      ZeroMemory(a[i]); a[i].status=VG_PLAN_FEASIBLE; a[i].complete=true; a[i].geometry_metrics_complete=true;
      VGBuildGeometry(ladder,signal,cfg,1|(i==0 ? 0 : 1<<i),a[i].plan);
      a[i].nrd=0.2+i; a[i].rbr=0.1+i; a[i].loss=10.0+i;
      a[i].peak_lots=0.01+0.01*i; a[i].coverage=5.0*i;
      a[i].ase=(i==0 ? EMPTY_VALUE : (i==1 ? 0.6 : 0.1));
     }
   bool fallback;
   Check(VGSelectGeometry(a,3,RECOVERY_FIRST,true,fallback)==1 && !fallback,
         "Recovery prioritizes feasible accumulation when requested");
   Check(VGSelectGeometry(a,3,SPACING_FIRST,true,fallback)==2 &&
         VGSelectGeometry(a,3,COVERAGE_FIRST,true,fallback)==2,
         "Spacing and coverage select their respective Pareto multi-entry winner");
   Check(VGSelectGeometry(a,3,RECOVERY_FIRST,false,fallback)==0 &&
         VGSelectGeometry(a,3,SPACING_FIRST,false,fallback)==0 &&
         VGSelectGeometry(a,3,COVERAGE_FIRST,false,fallback)==2,
         "Singleton comparison uses recovery ordering instead of fabricated ASE");
   a[1].geometry_metrics_complete=false; a[2].geometry_metrics_complete=false;
   Check(VGSelectGeometry(a,3,RECOVERY_FIRST,true,fallback)==-1 && fallback,
         "Missing multi-entry metrics invoke normalized fallback instead of accidental singleton");
   a[1].status=VG_PLAN_BUDGET; a[2].status=VG_PLAN_BUDGET;
   Check(VGSelectGeometry(a,3,SPACING_FIRST,true,fallback)==0 && !fallback,
         "Single entry is allowed when no multi-entry geometry is financially feasible");
   a[0].status=VG_PLAN_BUDGET;
   Check(VGSelectGeometry(a,3,RECOVERY_FIRST,true,fallback)==-1 && !fallback,
         "No financially feasible geometry rejects opportunity without diagnostic fallback");
   // Same depth and entry count, different internal real-pivot selection.
   VGPlanResult tied[2];
   for(int i=0;i<2;i++)
     {
      ZeroMemory(tied[i]); tied[i].status=VG_PLAN_FEASIBLE; tied[i].complete=true;
      tied[i].geometry_metrics_complete=true;
      VGBuildGeometry(ladder,signal,cfg,i==0 ? 13 : 11,tied[i].plan);
      tied[i].coverage=15.0; tied[i].loss=12.0; tied[i].rbr=0.5;
      tied[i].nrd=1.0; tied[i].peak_lots=0.03; tied[i].ase=0.7;
     }
   Check(VGSelectGeometry(tied,2,RECOVERY_FIRST,true,fallback)==1,
         "Exact metric ties choose canonical original structural indices");
   VGPlanResult temp=tied[0]; tied[0]=tied[1]; tied[1]=temp;
   Check(VGSelectGeometry(tied,2,RECOVERY_FIRST,true,fallback)==0,
         "Canonical tie is independent of enumeration order");
   tied[0].loss=11.0; tied[0].nrd=0.8; tied[0].ase=1.2;
   tied[1].ase=0.15;
   Check(!VGGeometryOnFrontier(tied,2,1,2,false) &&
         VGGeometryOnFrontier(tied,2,1,2,true) &&
         VGSelectGeometry(tied,2,SPACING_FIRST,true,fallback)==1,
         "Seventh ASE objective preserves a spacing-efficient candidate dominated on six objectives");
   VGVWAPSnapshot micro; ZeroMemory(micro);
   const datetime now=D'2026.11.23 10:10:00';
   micro.valid=true; micro.anchor=D'2026.11.23 10:00:00'; micro.sigma=2.0; micro.observations=9;
   Check(!VGVolatilityReady(micro,now,PERIOD_H1,1.0),"Nine observations are immature");
   micro.observations=10;
   Check(VGVolatilityReady(micro,now,PERIOD_H1,1.0) &&
         !VGVolatilityReady(micro,now+3600,PERIOD_H1,1.0) &&
         !VGVolatilityReady(micro,now,PERIOD_H1,3.0),"Readiness requires current anchor and usable tick-scale volatility");
  }

// --- Profile resolution ---
void ProfileResolutionScenarios()
  {
   VGConfig config; ZeroMemory(config);
   config.deviation=2.5; config.initial_lot=0.0; config.recovery_offset=2;
   config.invalidation_offset=1; config.magic=26112801; config.loss_cap=0.0;
   config.max_grid_entries=7; config.profit_lock_percent=65.0;
   config.grid_risk_percent=1.5; config.account_risk_percent=4.0;
   string reason;
   Check(VGResolvePublicConfig(INTRADAY,ADAPTIVE_17,config) && VGValidateConfig(config,reason) &&
         config.macro_tf==PERIOD_D1 && config.pivot_tf==PERIOD_H4 && config.micro_tf==PERIOD_M15 && !config.custom_profile,
         "Public INTRADAY profile resolves D1/H4/M15");
   Check(VGResolvePublicConfig(SCALPER,ADAPTIVE_17,config) && VGValidateConfig(config,reason) &&
         config.macro_tf==PERIOD_H8 && config.pivot_tf==PERIOD_H1 && config.micro_tf==PERIOD_M3 && !config.custom_profile,
         "Public SCALPER profile resolves H8/H1/M3");
   Check(config.planning_policy==ADAPTIVE_17 && config.exit_policy==ADAPTIVE && config.pivot_type==Camarilla &&
         config.regime_filter && config.max_grid_entries==7 && config.profit_lock_percent==65.0 &&
         config.deviation==2.5 && config.grid_risk_percent==1.5,
         "ADAPTIVE_17 retains its applicable public settings and mandatory gates");
   bool legacy_ok=true;
   for(int policy=0;policy<3;policy++)
     {
      config.max_grid_entries=7; config.profit_lock_percent=65.0;
      if(!VGResolvePublicConfig(SCALPER,(VG_PLANNING_POLICY)policy,config) || !VGValidateConfig(config,reason) ||
         config.planning_policy!=(VG_PLANNING_POLICY)policy || config.exit_policy!=STRUCTURAL ||
         config.pivot_type!=Camarilla || config.entry_mode!=BANDS || !config.regime_filter ||
         config.max_levels!=6 || config.fixed_tp_max!=2 || config.trailing_offset!=1 ||
         config.max_grid_entries!=8 || config.profit_lock_percent!=50.0 ||
         config.geometry_rule!=COVERAGE_FIRST || !config.prefer_multi_entry ||
         config.macro_tf!=PERIOD_H8 || config.pivot_tf!=PERIOD_H1 || config.micro_tf!=PERIOD_M3 ||
         config.recovery_offset!=2 || config.invalidation_offset!=1 || config.grid_risk_percent!=1.5 ||
         config.account_risk_percent!=4.0 || config.deviation!=2.5) legacy_ok=false;
     }
   Check(legacy_ok,"All legacy planners use internal defaults and compatible public settings");
   Check(!VGResolvePublicConfig((VG_TIMEFRAME_PROFILE)2,ADAPTIVE_17,config) &&
         !VGResolvePublicConfig(INTRADAY,(VG_PLANNING_POLICY)4,config),
         "Invalid public profile or policy rejected without fallback");
  }

void OpportunityContextScenarios()
  {
   const datetime now=D'2026.01.05 10:30:00';
   VGConfig config; ZeroMemory(config); config.profile=INTRADAY;
   config.macro_tf=PERIOD_D1; config.pivot_tf=PERIOD_H4; config.micro_tf=PERIOD_M15;
   VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=3; ladder.classified=true;
   ladder.period=VGAnchor(now,config.pivot_tf); ladder.source=ladder.period-14400;
   for(int i=0;i<3;i++) { ladder.prices[i]=90.0+10.0*i; ladder.buy_zone[i]=VG_DEEP; }
   VGVWAPSnapshot macro,micro; ZeroMemory(macro); ZeroMemory(micro);
   macro.valid=true; macro.value=90.0; macro.anchor=VGAnchor(now,config.macro_tf); macro.observations=630;
   micro.valid=true; micro.value=110.0; micro.sigma=5.0; micro.anchor=ladder.period; micro.observations=150;
   CVGExtendedSignals signals; VGEntrySignal signal;
   signals.Evaluate(100.0,101.0,macro,ladder,true,signal);
   Check(signal.direction==VG_NEUTRAL && signal.previous_quote==EMPTY_VALUE,"Context baseline cannot supply a phantom opportunity");
   signals.Evaluate(99.0,100.0,macro,ladder,true,signal);
   Check(signal.direction==VG_BUY && signal.previous_quote==101.0 && signal.eligible_mask==7 && signal.blocked_mask==0,
         "Context retains the actual pre-cross executable quote and masks");
   MqlTick tick; ZeroMemory(tick); tick.time=now; tick.time_msc=(long)now*1000; tick.bid=99.0; tick.ask=100.0;
   VGRegimeDecision regime; ZeroMemory(regime); regime.known=true; regime.observed_bar=now-900; regime.samples=20;
   VGPlanningContext planning; ZeroMemory(planning); planning.costs_known=true; planning.ledger_known=true;
   const string detail=VGROpportunityContext(1,config,tick,signal,macro,micro,now-60,regime,ladder,
                                            planning,VG_COST_KNOWN,true,true,10.0,40.0);
   Check(StringFind(detail,"opportunity=1;direction=1;quote=100.0000000000;pivot=100.0000000000;previous_quote=101.0000000000")>=0 &&
         StringFind(detail,";pivot_sigma_distance=-2.0000000000;")>=0 &&
         StringFind(detail,";entry_cost=0.0000000000;exit_cost=0.0000000000;")>=0,
         "Context captures known zero costs and independently expected normalized distance");
   signals.Evaluate(99.0,100.0,macro,ladder,true,signal);
   Check(signal.direction==VG_NEUTRAL && signal.previous_quote==EMPTY_VALUE,"Same-millisecond stationary quote cannot duplicate an opportunity");
   signals.Evaluate(100.0,101.0,macro,ladder,false,signal);
   signals.Evaluate(99.0,100.0,macro,ladder,true,signal);
   Check(signal.direction==VG_NEUTRAL && signal.previous_quote==EMPTY_VALUE,"Gate reopening only establishes a baseline");
   signals.Evaluate(100.0,101.0,macro,ladder,true,signal);
   signals.Evaluate(99.0,100.0,macro,ladder,true,signal);
   planning.costs_known=false; regime.known=false;
   const string unknown=VGROpportunityContext(2,config,tick,signal,macro,micro,now-60,regime,ladder,
                                              planning,VG_COST_UNAVAILABLE,false,false,EMPTY_VALUE,EMPTY_VALUE);
   Check(StringFind(unknown,";ker=NA;expansion=NA;p80=NA;")>=0 &&
         StringFind(unknown,";entry_cost=NA;exit_cost=NA;")>=0 &&
         StringFind(unknown,";budget=NA;ceiling=NA;planning_ready=0")>=0,
         "Unknown research inputs remain unknown rather than numeric zero");
  }

void ExtendedGeometryScenarios()
  {
   MqlRates previous; ZeroMemory(previous);
   previous.time=D'2026.11.23 08:00:00'; previous.high=112.0; previous.low=88.0; previous.close=100.0;
   const datetime anchor=previous.time+3600;
   VGExtendedLadder ladder;
   Check(VGBuildExtendedLadder(previous,anchor,0.1,ladder) && ladder.count==17 &&
         MathAbs(ladder.prices[0]-60.4)<1e-8 && MathAbs(ladder.prices[7]-97.8)<1e-8 &&
         ladder.prices[8]==100.0 && MathAbs(ladder.prices[9]-102.2)<1e-8 && MathAbs(ladder.prices[16]-139.6)<1e-8,
         "Extended 8x8 preserves classic inner and experimental outer references");
   VGVWAPSnapshot pivot; pivot.valid=true; pivot.anchor=anchor; pivot.value=100.0; pivot.sigma=4.4; pivot.observations=10;
   Check(VGClassifyExtended(pivot,anchor+600,PERIOD_H1,2.0,ladder) &&
         ladder.depth[8]==VG_NEAR && ladder.depth[0]==VG_FAR && ladder.depth[16]==VG_FAR &&
         ladder.depth[5]==VG_NEAR && ladder.depth[11]==VG_NEAR,
         "Symmetric tie across near boundary stays together in nearer class");
   Check(VGExtendedZone(VG_BUY,100,100,90,110)==VG_SHALLOW && VGExtendedZone(VG_BUY,90,100,90,110)==VG_MODERATE &&
         VGExtendedZone(VG_BUY,110,100,90,110)==VG_SHALLOW && VGExtendedZone(VG_BUY,111,100,90,110)==VG_EXCLUDED &&
         VGExtendedZone(VG_SELL,100,100,90,110)==VG_SHALLOW && VGExtendedZone(VG_SELL,110,100,90,110)==VG_MODERATE &&
         VGExtendedZone(VG_SELL,90,100,90,110)==VG_SHALLOW && VGExtendedZone(VG_SELL,89,100,90,110)==VG_EXCLUDED,
         "BUY and SELL boundary equality follows approved zones");
   pivot.observations=9;
   Check(!VGClassifyExtended(pivot,anchor+540,PERIOD_H1,2.0,ladder) && VGExtendedEligibleMask(ladder,VG_BUY)==0,
         "Nine completed M1 observations cannot authorize extended exposure");
   pivot.observations=10; VGClassifyExtended(pivot,anchor+600,PERIOD_H1,2.0,ladder);
   VGVWAPSnapshot macro=pivot; macro.value=50.0;
   CVGExtendedSignals signals; VGEntrySignal signal;
   signals.Evaluate(106.0,106.0,macro,ladder,true,signal);
   Check(signal.direction==VG_NEUTRAL,"First eligible extended quote seeds only");
   signals.Evaluate(97.8,97.8,macro,ladder,true,signal);
   Check(signal.direction==VG_BUY && MathAbs(signal.pivot-97.8)<1e-8,"BUY gap selects deepest crossed real price");
   signals.Evaluate(97.8,97.8,macro,ladder,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Stationary quote cannot replay crossing");
   signals.Evaluate(106.0,106.0,macro,ladder,false,signal);
   signals.Evaluate(95.0,95.0,macro,ladder,true,signal);
   Check(signal.direction==VG_NEUTRAL,"Reopened gate cannot replay missed crossing");
   Check(VGAdverseCross(VG_SELL,100.0,102.2,102.2) && !VGAdverseCross(VG_SELL,102.2,102.2,102.2) &&
         !VGAdverseCross(VG_BUY,97.8,100.0,100.0),"Executable adverse equality is directional");
   previous.high=100.1; previous.low=99.9;
   Check(VGBuildExtendedLadder(previous,anchor,1.0,ladder)==false && ladder.count==1 && ladder.alias_mask[0]==131071,
         "Collapsed executable slots retain aliases without synthetic levels");
  }

void StructuralMemoryScenarios()
  {
   VGPlan plan; ZeroMemory(plan);
   plan.ladder.count=5; plan.ladder.period=100; plan.ladder.source=50;
   for(int i=0;i<5;i++) plan.ladder.prices[i]=80.0+10.0*i;
   plan.direction=VG_BUY; plan.start=2; plan.depth=1; plan.selected_mask=1; plan.invalidation_index=0;
   VGStructuralCorridor buy,sell; VGStructuralMemory memory; ZeroMemory(memory);
   Check(VGMakeCorridor(plan,1,1000,VG_STRUCTURAL_SL,buy) && buy.entry==100.0 &&
         buy.invalidation==80.0 && buy.rearm==110.0 && VGMemoryAdd(memory,buy),
         "Structural loss uses original full ladder including unselected favorable neighbor");
   Check(VGCorridorContains(buy,VG_BUY,80.0) && VGCorridorContains(buy,VG_BUY,105.0) &&
         !VGCorridorContains(buy,VG_BUY,110.0) && !VGCorridorContains(buy,VG_SELL,100.0) &&
         !VGCorridorContains(buy,VG_BUY,79.0),"BUY corridor inclusive invalidation, exclusive recovery and directional");
   plan.direction=VG_SELL; plan.invalidation_index=4;
   Check(VGMakeCorridor(plan,2,1000,VG_STRUCTURAL_INTENT,sell) && sell.rearm==90.0 &&
         VGCorridorContains(sell,VG_SELL,120.0) && VGCorridorContains(sell,VG_SELL,105.0) &&
         !VGCorridorContains(sell,VG_SELL,90.0) && VGMemoryAdd(memory,sell),"SELL mirrored corridor and independent ownership");
   plan.start=0;
   VGStructuralCorridor missing;
   Check(!VGMakeCorridor(plan,3,1000,VG_STRUCTURAL_SL,missing),"Missing frozen favorable reference never synthesized");
   Check(VGMemoryAdd(memory,buy) && memory.count==2,"Repeated origin never duplicates a corridor");
   VGStructuralCorridor overlap=buy; overlap.origin=3; overlap.rearm=120.0; overlap.entry=110.0;
   Check(VGMemoryAdd(memory,overlap) && memory.count==3,"Overlapping thresholds remain independent");
   Check(VGMemoryRearm(memory,110.0,111.0,1000)==0 && VGMemoryRearm(memory,109.0,110.0,1001)==0 &&
         VGMemoryRearm(memory,110.0,109.0,1002)==0,"Closure tick, entry-side touch and invalid quote cannot rearm");
   Check(VGMemoryRearm(memory,110.0,111.0,1003)==1 && memory.count==2 &&
         VGMemoryBlocked(memory,VG_BUY,100.0) && VGMemoryBlocked(memory,VG_SELL,100.0),"One recovered BUY does not clear overlapping or SELL memory");
   Check(VGMemoryRearm(memory,89.0,90.0,1004)==1 && memory.count==1 &&
         !VGMemoryBlocked(memory,VG_SELL,100.0),"SELL rearms on executable Ask equality");
   VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=5; ladder.classified=true;
   for(int i=0;i<5;i++) { ladder.prices[i]=80.0+10.0*i; ladder.buy_zone[i]=VG_DEEP; ladder.sell_zone[i]=VG_DEEP; }
   VGVWAPSnapshot macro; ZeroMemory(macro); macro.valid=true; macro.value=50.0;
   CVGExtendedSignals signals; VGEntrySignal signal;
   ZeroMemory(memory); VGMemoryAdd(memory,buy);
   int blocked=VGMemoryBlockedMask(memory,VG_BUY,ladder.prices,ladder.count);
   signals.Evaluate(125,125,macro,ladder,true,signal,blocked);
   signals.Evaluate(95,95,macro,ladder,true,signal,blocked);
   Check(signal.direction==VG_BUY && signal.pivot==110.0,"Blocked deepest references removed before crossed eligible selection");
   signals.Evaluate(105,105,macro,ladder,true,signal,blocked);
   signals.Evaluate(95,95,macro,ladder,true,signal,blocked);
   Check(signal.direction==VG_NEUTRAL,"All crossed references blocked; no uncrossed fallback");
   VGMemoryRearm(memory,110,110,1005); signals.Reset();
   signals.Evaluate(95,95,macro,ladder,true,signal,0);
   Check(signal.direction==VG_NEUTRAL,"Release seeds only; no replay");
   signals.Evaluate(105,105,macro,ladder,true,signal,0);
   signals.Evaluate(95,95,macro,ladder,true,signal,0);
   Check(signal.direction==VG_BUY && signal.pivot==100.0,"Subsequent independent fresh adverse cross permitted");
   ZeroMemory(memory);
   bool full=true;
   for(int i=0;i<VG_MEMORY_CAPACITY;i++) { buy.origin=i+1; if(!VGMemoryAdd(memory,buy)) full=false; }
   buy.origin=VG_MEMORY_CAPACITY+1;
   Check(full && !VGMemoryAdd(memory,buy) && memory.count==VG_MEMORY_CAPACITY && memory.records[0].origin==1,
         "Capacity never evicts an active record");
  }

void StructuralQuoteObservationScenarios()
  {
   // AC22: callback order can contain distinct executable quotes in one millisecond.
   for(int side=0;side<2;side++)
     {
      const VG_DIRECTION direction=side==0 ? VG_BUY : VG_SELL;
      const string label=side==0 ? "BUY" : "SELL";
      VGStructuralMemory memory; ZeroMemory(memory);
      VGStructuralCorridor corridor; ZeroMemory(corridor);
      corridor.origin=1; corridor.closed_ms=1000; corridor.direction=direction; corridor.cause=VG_STRUCTURAL_SL;
      corridor.entry=100; corridor.invalidation=side==0 ? 90 : 110; corridor.rearm=side==0 ? 110 : 90;
      VGMemoryAdd(memory,corridor);
      long last_observed_ms=0;
      MqlTick tick; ZeroMemory(tick);
      tick.bid=side==0 ? 110 : 89; tick.ask=side==0 ? 111 : 90;
      Check(!VGObserveStructuralQuote(tick,last_observed_ms) && last_observed_ms==0,
            label+" missing quote timestamp is not an observed recovery");
      tick.time_msc=1000;
      Check(VGObserveStructuralQuote(tick,last_observed_ms) &&
            VGMemoryRearm(memory,tick.bid,tick.ask,tick.time_msc)==0 && memory.count==1,
            label+" observed closure-time quote cannot rearm");
      tick.time_msc=2000; tick.bid=111; tick.ask=110;
      Check(!VGObserveStructuralQuote(tick,last_observed_ms) && last_observed_ms==1000 && memory.count==1,
            label+" invalid quote cannot advance observation or release corridor");
      tick.bid=side==0 ? 109 : 90; tick.ask=side==0 ? 110 : 91;
      Check(VGObserveStructuralQuote(tick,last_observed_ms) &&
            VGMemoryRearm(memory,tick.bid,tick.ask,tick.time_msc)==0 && memory.count==1,
            label+" later entry-side-only touch leaves corridor blocked");
      tick.time_msc=1999; tick.bid=side==0 ? 110 : 89; tick.ask=side==0 ? 111 : 90;
      Check(!VGObserveStructuralQuote(tick,last_observed_ms) && last_observed_ms==2000 && memory.count==1,
            label+" older executable recovery quote is rejected");
      tick.time_msc=2000;
      const bool released=VGObserveStructuralQuote(tick,last_observed_ms) &&
                          VGMemoryRearm(memory,tick.bid,tick.ask,tick.time_msc)==1;
      Check(released && memory.count==0,label+" distinct same-millisecond quote rearms at executable equality");
      const int repeated=VGObserveStructuralQuote(tick,last_observed_ms) ?
                         VGMemoryRearm(memory,tick.bid,tick.ask,tick.time_msc) : 0;
      Check(repeated==0,label+" identical same-millisecond repeat cannot release an origin twice");
     }
  }

void StructuralClosureTimestampScenarios()
  {
   // Explicit callback chronology, independent of broker request execution delay.
   for(int side=0;side<2;side++)
     {
      const string label=side==0 ? "BUY" : "SELL";
      VGStructuralMemory memory; ZeroMemory(memory);
      VGStructuralCorridor c; ZeroMemory(c);
      c.origin=7; c.closed_ms=1000; c.direction=side==0 ? VG_BUY : VG_SELL;
      c.cause=VG_STRUCTURAL_SL; c.entry=100; c.invalidation=side==0 ? 90 : 110; c.rearm=side==0 ? 110 : 90;
      VGMemoryAdd(memory,c);
      CVGStructuralQuotes quotes; quotes.Reset();
      MqlTick tick; ZeroMemory(tick); tick.time_msc=1000;
      tick.bid=side==0 ? 109 : 90; tick.ask=side==0 ? 110 : 91;
      // Flat+memory has committed at this snapshot; observing it again is the closure callback.
      quotes.BeginTick(); quotes.Committed(c,tick);
      quotes.Observe(tick);
      Check(quotes.Rearm(memory,tick)==0 && !quotes.Observe(tick) && memory.count==1,
            label+" handoff callback and cached closure snapshot cannot rearm");
      tick.bid=111; tick.ask=110;
      quotes.BeginTick();
      Check(!quotes.Observe(tick) && quotes.Rearm(memory,tick)==0 && memory.count==1,
            label+" invalid equal-time snapshot cannot rearm");
      tick.time_msc=999; tick.bid=side==0 ? 110 : 89; tick.ask=side==0 ? 111 : 90;
      quotes.BeginTick();
      Check(!quotes.Observe(tick) && quotes.Rearm(memory,tick)==0 && memory.count==1,
            label+" older recovery snapshot cannot rearm");
      tick.time_msc=1000;
      quotes.BeginTick();
      const bool observed=quotes.Observe(tick);
      Check(observed && quotes.Rearm(memory,tick)==1 && memory.count==0,
            label+" later distinct executable quote at committed closure millisecond rearms");
      quotes.Released(c.origin);
      quotes.BeginTick();
      Check(!quotes.Observe(tick) && quotes.Rearm(memory,tick)==0,
            label+" repeated recovery snapshot cannot release twice");
      // A fresh session cannot infer that an equal-stamp quote came after the durable close.
      quotes.Reset(); ZeroMemory(memory); VGMemoryAdd(memory,c);
      quotes.BeginTick();
      Check(quotes.Observe(tick) && quotes.Rearm(memory,tick)==0 && memory.count==1,
            label+" restored corridor rejects ambiguous equal-time recovery");
      tick.time_msc=1001;
      quotes.BeginTick();
      Check(quotes.Observe(tick) && quotes.Rearm(memory,tick)==1 && memory.count==0,
            label+" restored corridor accepts observed strictly later recovery");
      // Two independently committed origins at one stamp keep their own closure snapshots.
      quotes.Reset(); ZeroMemory(memory);
      VGStructuralCorridor overlap=c; overlap.origin=8;
      overlap.entry=side==0 ? 110 : 90; overlap.rearm=side==0 ? 120 : 80;
      VGMemoryAdd(memory,c); VGMemoryAdd(memory,overlap);
      tick.time_msc=1000; tick.bid=side==0 ? 109 : 90; tick.ask=side==0 ? 110 : 91;
      quotes.BeginTick(); quotes.Committed(c,tick); quotes.Observe(tick);
      tick.bid=side==0 ? 108 : 91; tick.ask=side==0 ? 109 : 92;
      quotes.BeginTick(); quotes.Committed(overlap,tick); quotes.Observe(tick);
      Check(quotes.Rearm(memory,tick)==0 && memory.count==2,
            label+" second committed closure callback cannot release an overlapping origin");
      tick.bid=side==0 ? 110 : 89; tick.ask=side==0 ? 111 : 90;
      quotes.BeginTick();
      Check(quotes.Observe(tick) && quotes.Rearm(memory,tick)==1 && memory.count==1 && memory.records[0].origin==8,
            label+" equal-time proof releases only the independently recovered origin");
      quotes.Released(c.origin);
      tick.bid=side==0 ? 120 : 79; tick.ask=side==0 ? 121 : 80;
      quotes.BeginTick();
      Check(quotes.Observe(tick) && quotes.Rearm(memory,tick)==1 && memory.count==0,
            label+" second equal-time origin retains its independent proof");
      quotes.Released(overlap.origin);
      ZeroMemory(memory); c.origin=9; VGMemoryAdd(memory,c);
      tick.bid=side==0 ? 121 : 78; tick.ask=side==0 ? 122 : 79;
      quotes.BeginTick();
      Check(quotes.Observe(tick) && quotes.Rearm(memory,tick)==0 && memory.count==1,
            label+" released proof cannot be reused by a different origin");
      // An older independent corridor can recover while another origin commits.
      quotes.Reset(); ZeroMemory(memory); c.origin=7; c.closed_ms=999;
      VGMemoryAdd(memory,c); VGMemoryAdd(memory,overlap);
      tick.time_msc=999; tick.bid=side==0 ? 109 : 90; tick.ask=side==0 ? 110 : 91;
      quotes.BeginTick(); quotes.Committed(c,tick); quotes.Observe(tick);
      tick.time_msc=1000; tick.bid=side==0 ? 110 : 89; tick.ask=side==0 ? 111 : 90;
      quotes.BeginTick(); quotes.Committed(overlap,tick);
      Check(quotes.Observe(tick) && quotes.Rearm(memory,tick)==1 && memory.count==1 && memory.records[0].origin==8,
            label+" another origin handoff callback can recover an older independent corridor");
      // Manage may read internal execution B after OnTick already captured outer A.
      quotes.Reset(); ZeroMemory(memory); c.closed_ms=1000; VGMemoryAdd(memory,c);
      MqlTick outer=tick; // A is already at R, but was read BEFORE the inner handoff quote B.
      tick.bid=side==0 ? 109 : 90; tick.ask=side==0 ? 110 : 91;
      quotes.BeginTick(); quotes.Committed(c,tick);
      VGStructuralMemory speculative=memory;
      Check(quotes.Observe(outer) && quotes.Rearm(speculative,outer)==0 && speculative.count==1,
            label+" pre-handoff outer snapshot cannot prove equal-time recovery in the closure callback");
      // The next callback supplies C, distinct from both A and B at the unchanged broker stamp.
      outer.bid=side==0 ? 111 : 88; outer.ask=side==0 ? 112 : 89;
      quotes.BeginTick();
      Check(quotes.Observe(outer) && quotes.Rearm(memory,outer)==1 && memory.count==0,
            label+" later callback distinct quote proves recovery after an inner handoff");
     }
  }

void StructuralStoreScenarios()
  {
   const string path=StringFormat("VG_A03_test_%I64d_%I64u.bin",ChartID(),GetTickCount64());
   const ulong scope=12345;
   VGBasketRecord flat,loaded; VGInitFlatRecord(flat);
   VGStructuralMemory memory,restored; ZeroMemory(memory); ZeroMemory(restored);
   VGCloseEvidence proof,read_proof; ZeroMemory(proof); ZeroMemory(read_proof);
   VGStructuralCorridor c; ZeroMemory(c); c.origin=7; c.closed_ms=1000; c.direction=VG_BUY;
   c.cause=VG_STRUCTURAL_SL; c.entry=100; c.invalidation=90; c.rearm=110;
   VGMemoryAdd(memory,c); memory.last_handoff=7;
   long generation=0,read_generation=0; bool basket_valid=false;
   Check(VGSaveMemoryState(path,0,scope,generation,flat,memory,proof) && generation==1 &&
         VGLoadMemoryState(path,0,scope,read_generation,loaded,restored,read_proof,basket_valid) && basket_valid &&
         read_generation==1 && restored.count==1 && VGMemoryBlocked(restored,VG_BUY,100),
         "Current memory state round trip restores frozen corridor and generation");
   Check(!VGLoadMemoryState(path,0,scope+1,read_generation,loaded,restored,read_proof,basket_valid),
         "Memory ownership mismatch cannot restore admission state");
   VGMemoryRearm(memory,110,110,1001);
   Check(VGSaveMemoryState(path,0,scope,generation,flat,memory,proof) && generation==2 &&
         VGLoadMemoryState(path,0,scope,read_generation,loaded,restored,read_proof,basket_valid) && restored.count==0 &&
         restored.last_handoff==7 && VGMemoryAdd(restored,c) && restored.count==0,
         "Durable rearm retains completed origin checkpoint without resurrection");
   c.origin=8; VGMemoryAdd(memory,c); memory.last_handoff=8;
   Check(VGPrepareMemoryState(path,0,scope,generation,flat,memory,proof) &&
         VGLoadMemoryState(path,0,scope,read_generation,loaded,restored,read_proof,basket_valid) &&
         read_generation==3 && restored.count==1 && restored.records[0].origin==8,
         "Restart finishes a complete sealed prepared generation exactly once");
   generation=read_generation;
   Check(VGLoadMemoryState(path,0,scope,read_generation,loaded,restored,read_proof,basket_valid) &&
         read_generation==3 && restored.count==1,"Repeated restore cannot repeat prepared handoff");
   // The old marker remains independently available after an interrupted unsealed write.
   const int incomplete=FileOpen(path+".tmp",FILE_BIN|FILE_WRITE);
   if(incomplete!=INVALID_HANDLE) { FileWriteInteger(incomplete,9); FileClose(incomplete); }
   Check(incomplete!=INVALID_HANDLE && !VGLoadMemoryState(path,0,scope,read_generation,loaded,restored,read_proof,basket_valid) &&
         basket_valid,"Unsealed write blocks admission but retains verified basket payload");
   FileDelete(path+".tmp",0);
   Check(FileDelete(path,0) && !VGLoadMemoryState(path,0,scope,read_generation,loaded,restored,read_proof,basket_valid) &&
         FileIsExist(path+".seal",0),"Missing initialized primary is not a new identity");
   FileDelete(path+".seal",0); FileDelete(path+".tmp",0); FileDelete(path+".seal.tmp",0);
  }

void InterruptedLegacyStoreScenarios()
  {
   const string path=StringFormat("VG_A03_legacy_interrupt_%I64d_%I64u.bin",ChartID(),GetTickCount64());
   VGBasketRecord stored,loaded; VGInitFlatRecord(stored); VGInitFlatRecord(loaded);
   stored.phase=VG_CLOSING; stored.identity=123;
   stored.plan.direction=VG_BUY; stored.plan.start=2; stored.plan.depth=2;
   stored.plan.invalidation_index=0; stored.plan.ladder.count=4;
   for(int i=0;i<4;i++) stored.plan.ladder.prices[i]=90.0+5.0*i;
   stored.base_lot=0.01; stored.fixed_tp_max=2; stored.recovery_offset=2; stored.trailing_offset=1;
   stored.executed=1; stored.deepest=1; stored.reached=1; stored.filled_mask=1; stored.member_count=1;
   stored.ids[0]=42; stored.volumes[0]=0.01; stored.levels[0]=1;
   stored.pending_level=2; stored.pending_order=202; stored.pending_time=1; stored.pending_deal=302;
   stored.pending_retcode=TRADE_RETCODE_TIMEOUT;
   stored.close_ticket=101; stored.close_identifier=42; stored.close_order=201;
   stored.close_volume=0.01; stored.close_time=1; stored.close_tag=1000; stored.close_retcode=TRADE_RETCODE_TIMEOUT;
   stored.trailing_armed=true; stored.trail_stop=100; stored.trail_reached=1;
   stored.sl_pending_ticket=101; stored.sl_pending_stop=100;
   const int primary=FileOpen(path,FILE_BIN|FILE_WRITE);
   bool written=primary!=INVALID_HANDLE;
   if(written) { written=FileWriteStruct(primary,stored)==sizeof(stored); FileClose(primary); }
   const int pending=FileOpen(path+".tmp",FILE_BIN|FILE_WRITE);
   written=written && pending!=INVALID_HANDLE;
   if(pending!=INVALID_HANDLE) { FileWriteInteger(pending,10); FileClose(pending); }
   ulong original_digest=0,pending_digest=0,original_after=0,pending_after=0;
   written=written && VGValidateBasketRecord(stored) && VGMemoryDigest(path,0,0,sizeof(stored),original_digest) &&
           VGMemoryDigest(path+".tmp",0,0,4,pending_digest);
   Check(written,"Interrupted legacy fixture has valid ownership, stop geometry and pending execution facts");
   VGStructuralMemory memory; VGCloseEvidence proof; ZeroMemory(memory); ZeroMemory(proof);
   long generation=0; bool known=false;
   const bool admitted=VGLoadMemoryState(path,0,12345,generation,loaded,memory,proof,known);
   Check(written && !admitted && known && generation==0 && loaded.identity==123 && loaded.member_count==1 &&
         loaded.ids[0]==42 && loaded.volumes[0]==0.01 && loaded.levels[0]==1 && loaded.phase==VG_CLOSING &&
         loaded.pending_level==2 && loaded.pending_order==202 && loaded.pending_time==1 && loaded.pending_deal==302 &&
         loaded.pending_retcode==TRADE_RETCODE_TIMEOUT && loaded.close_ticket==101 && loaded.close_identifier==42 &&
         loaded.close_order==201 && loaded.close_volume==0.01 && loaded.close_time==1 && loaded.close_tag==1000 &&
         loaded.close_retcode==TRADE_RETCODE_TIMEOUT && loaded.trailing_armed && loaded.trail_stop==100 &&
         VGInvalidation(loaded.plan)==90 && loaded.sl_pending_ticket==101 && loaded.sl_pending_stop==100 &&
         VGMemoryDigest(path,0,0,sizeof(stored),original_after) && original_after==original_digest &&
         VGMemoryDigest(path+".tmp",0,0,4,pending_after) && pending_after==pending_digest &&
         !FileIsExist(path+".seal",0) && !FileIsExist(path+".seal.tmp",0),
         "Interrupted legacy migration blocks admission and preserves validated protection and execution intents without writes");
   for(int fault=0;fault<3;fault++)
     {
      stored.ids[0]=fault==0 ? 0 : 42;
      const int damaged=FileOpen(path,FILE_BIN|FILE_WRITE);
      bool ready=damaged!=INVALID_HANDLE;
      if(ready) { ready=FileWriteStruct(damaged,stored)==sizeof(stored); FileClose(damaged); }
      const string marker=path+(fault==1 ? ".seal" : ".seal.tmp");
      if(fault>0)
        {
         const int unreadable=FileOpen(marker,FILE_BIN|FILE_WRITE);
         ready=ready && unreadable!=INVALID_HANDLE;
         if(unreadable!=INVALID_HANDLE) { FileWriteInteger(unreadable,10); FileClose(unreadable); }
        }
      ulong marker_digest=0,marker_after=0;
      ready=ready && VGMemoryDigest(path,0,0,sizeof(stored),original_digest) &&
            (fault==0 || VGMemoryDigest(marker,0,0,4,marker_digest));
      VGInitFlatRecord(loaded); known=false; generation=0;
      const bool accepted=VGLoadMemoryState(path,0,12345,generation,loaded,memory,proof,known);
      const bool retained=known && loaded.identity==123 && loaded.member_count==1 && loaded.ids[0]==42 &&
            loaded.volumes[0]==0.01 && loaded.levels[0]==1 && loaded.phase==VG_CLOSING &&
            loaded.pending_level==2 && loaded.pending_order==202 && loaded.pending_time==1 && loaded.pending_deal==302 &&
            loaded.pending_retcode==TRADE_RETCODE_TIMEOUT && loaded.close_ticket==101 && loaded.close_identifier==42 &&
            loaded.close_order==201 && loaded.close_volume==0.01 && loaded.close_time==1 && loaded.close_tag==1000 &&
            loaded.close_retcode==TRADE_RETCODE_TIMEOUT && loaded.trailing_armed && loaded.trail_stop==100 &&
            VGInvalidation(loaded.plan)==90 && loaded.sl_pending_ticket==101 && loaded.sl_pending_stop==100;
      const int read_primary=FileOpen(path,FILE_BIN|FILE_READ),read_pending=FileOpen(path+".tmp",FILE_BIN|FILE_READ);
      const int read_marker=fault>0 ? FileOpen(marker,FILE_BIN|FILE_READ) : INVALID_HANDLE;
      const bool same_sizes=read_primary!=INVALID_HANDLE && FileSize(read_primary)==sizeof(stored) &&
            read_pending!=INVALID_HANDLE && FileSize(read_pending)==4 &&
            (fault==0 || (read_marker!=INVALID_HANDLE && FileSize(read_marker)==4));
      if(read_primary!=INVALID_HANDLE) FileClose(read_primary);
      if(read_pending!=INVALID_HANDLE) FileClose(read_pending);
      if(read_marker!=INVALID_HANDLE) FileClose(read_marker);
      Check(ready && !accepted && generation==0 && same_sizes &&
            (fault==2 ? retained : !known && loaded.identity==0 && loaded.member_count==0) &&
            VGMemoryDigest(path,0,0,sizeof(stored),original_after) && original_after==original_digest &&
            VGMemoryDigest(path+".tmp",0,0,4,pending_after) && pending_after==pending_digest &&
            (fault==0 ? !FileIsExist(path+".seal",0) && !FileIsExist(path+".seal.tmp",0) :
             VGMemoryDigest(marker,0,0,4,marker_after) && marker_after==marker_digest) &&
            (fault!=2 || !FileIsExist(path+".seal",0)),
            fault==0 ? "Invalid legacy primary cannot supply invented protection during interruption" :
            (fault==1 ? "Unreadable committed seal never falls back to legacy protection" :
                        "Unreadable first prepared seal blocks admission and preserves validated legacy protection and execution intents without writes"));
      if(fault>0) FileDelete(marker,0);
     }
   FileDelete(path+".tmp",0);
   // A readable first marker still cannot replace valid historical protection
   // when its generation or prepared envelope cannot be fully verified.
   VGBasketRecord candidate=stored; candidate.identity=124; candidate.ids[0]=43; candidate.close_identifier=43;
   for(int stage=0;stage<4;stage++)
     {
      VGBasketRecord historical=stored;
      if(stage==2) historical.ids[0]=0;
      const int history=FileOpen(path,FILE_BIN|FILE_WRITE);
      bool ready=history!=INVALID_HANDLE;
      if(history!=INVALID_HANDLE) { ready=FileWriteStruct(history,historical)==sizeof(historical); FileClose(history); }
      ZeroMemory(memory); ZeroMemory(proof); memory.last_identity=124;
      ready=ready && VGPrepareMemoryState(path,0,12345,0,candidate,memory,proof);
      if(stage==0 || stage==3)
        {
         VGMemorySeal next;
         ready=ready && VGReadMemorySeal(path+".seal.tmp",0,12345,next);
         next.generation=2;
         const int marker=FileOpen(path+".seal.tmp",FILE_BIN|FILE_WRITE);
         ready=ready && marker!=INVALID_HANDLE;
         if(marker!=INVALID_HANDLE) { ready=FileWriteStruct(marker,next)==sizeof(next) && ready; FileClose(marker); }
        }
      else
        {
         const int damaged=FileOpen(path+".tmp",FILE_BIN|FILE_READ|FILE_WRITE);
         ready=ready && damaged!=INVALID_HANDLE;
         if(damaged!=INVALID_HANDLE)
           { ready=FileSeek(damaged,0,SEEK_END) && FileWriteInteger(damaged,10)==4 && ready; FileClose(damaged); }
        }
      if(stage==3)
        {
         const int committed=FileOpen(path+".seal",FILE_BIN|FILE_WRITE);
         ready=ready && committed!=INVALID_HANDLE;
         if(committed!=INVALID_HANDLE) { ready=FileWriteInteger(committed,10)==4 && ready; FileClose(committed); }
        }
      string files[4]; files[0]=path; files[1]=path+".tmp"; files[2]=path+".seal.tmp"; files[3]=path+".seal";
      ulong sizes[4],digests[4];
      const int file_count=stage==3 ? 4 : 3;
      for(int i=0;i<file_count;i++)
        {
         const int read=FileOpen(files[i],FILE_BIN|FILE_READ);
         if(read==INVALID_HANDLE) { ready=false; sizes[i]=0; }
         else { sizes[i]=FileSize(read); FileClose(read); }
         ready=VGMemoryDigest(files[i],0,0,sizes[i],digests[i]) && ready;
        }
      VGInitFlatRecord(loaded); known=false; generation=0; ZeroMemory(memory); ZeroMemory(proof);
      const bool accepted=VGLoadMemoryState(path,0,12345,generation,loaded,memory,proof,known);
      const long expected_identity=stage==2 ? 124 : 123;
      const ulong expected_member=stage==2 ? 43 : 42;
      const bool retained=known && loaded.identity==expected_identity && loaded.member_count==1 &&
            loaded.ids[0]==expected_member && loaded.volumes[0]==0.01 && loaded.levels[0]==1 &&
            loaded.phase==VG_CLOSING && loaded.pending_level==2 && loaded.pending_order==202 &&
            loaded.pending_deal==302 && loaded.pending_retcode==TRADE_RETCODE_TIMEOUT &&
            loaded.close_ticket==101 && loaded.close_identifier==expected_member && loaded.close_order==201 &&
            loaded.close_volume==0.01 && loaded.close_tag==1000 && loaded.close_retcode==TRADE_RETCODE_TIMEOUT &&
            loaded.trailing_armed && loaded.trail_stop==100 && VGInvalidation(loaded.plan)==90 &&
            loaded.sl_pending_ticket==101 && loaded.sl_pending_stop==100;
      bool unchanged=stage==3 || !FileIsExist(path+".seal",0);
      for(int i=0;i<file_count;i++)
        {
         const int read=FileOpen(files[i],FILE_BIN|FILE_READ);
         if(read==INVALID_HANDLE) unchanged=false;
         else { unchanged=FileSize(read)==sizes[i] && unchanged; FileClose(read); }
         ulong digest=0;
         unchanged=VGMemoryDigest(files[i],0,0,sizes[i],digest) && digest==digests[i] && unchanged;
        }
      Check(ready && !accepted && generation==0 && unchanged &&
            (stage==3 ? !known && loaded.identity==0 && loaded.member_count==0 : retained),
            stage==0 ? "Invalid first prepared generation retains validated legacy protection without writes" :
            (stage==1 ? "Damaged first prepared envelope retains historical protection instead of uncommitted candidate facts" :
            (stage==2 ? "Damaged prepared memory retains verified candidate basket when no valid historical primary exists" :
                        "Committed seal corruption blocks first prepared fallback to historical protection")));
      FileDelete(path+".tmp",0); FileDelete(path+".seal.tmp",0);
      if(stage==3) FileDelete(path+".seal",0);
     }
   FileDelete(path,0); FileDelete(path+".tmp",0);
  }

void StructuralClosureScenarios()
  {
   Check(VGDisarmDecision(true,true,-1.0,VG_STRUCTURAL_SL)==VG_DISARM_REQUIRED &&
         VGDisarmDecision(true,true,-1.0,VG_STRUCTURAL_INTENT)==VG_DISARM_REQUIRED,
         "Only confirmed realized loss with verified structural attribution disarms");
   Check(VGDisarmDecision(true,true,0.0,VG_STRUCTURAL_SL)==VG_DISARM_SKIP &&
         VGDisarmDecision(true,true,1.0,VG_STRUCTURAL_INTENT)==VG_DISARM_SKIP &&
         VGDisarmDecision(true,true,-1.0,VG_STRUCTURAL_OTHER)==VG_DISARM_SKIP,
         "Zero, profit, and known nonstructural loss never disarm");
   Check(VGDisarmDecision(false,true,-1.0,VG_STRUCTURAL_SL)==VG_DISARM_UNRESOLVED &&
         VGDisarmDecision(true,false,-1.0,VG_STRUCTURAL_SL)==VG_DISARM_UNRESOLVED &&
         VGDisarmDecision(true,true,-1.0,VG_STRUCTURAL_UNKNOWN)==VG_DISARM_UNRESOLVED,
         "Partial, unknown ledger and unresolved attribution cannot release admission");
   VGClosureDeal facts; ZeroMemory(facts); facts.reason=DEAL_REASON_SL; facts.stop=90.0;
   Check(VGStopAttribution(facts,90.0,0.1,true)==VG_STRUCTURAL_SL &&
         VGStopAttribution(facts,90.0,0.1,false)==VG_STRUCTURAL_UNKNOWN,
         "Verified owned exit deal, not generic SL or unverified ownership, establishes the original hard SL");
   facts.stop=105.0;
   Check(VGStopAttribution(facts,90.0,0.1,true)==VG_STRUCTURAL_OTHER,
         "A verified different stop does not qualify as hard structural invalidation");
   facts.stop=0.0;
   const bool missing=VGStopAttribution(facts,90.0,0.1,true)==VG_STRUCTURAL_UNKNOWN;
   facts.stop=EMPTY_VALUE;
   Check(missing && VGStopAttribution(facts,90.0,0.1,true)==VG_STRUCTURAL_UNKNOWN,
         "Missing SL evidence is not structural attribution");
   // Synthetic symmetric stop-deal regressions with three-decimal prices and no order metadata.
   facts.stop=90.747; facts.order=0;
   Check(VGDisarmDecision(true,true,-4.25,VGStopAttribution(facts,90.747,0.001,true))==VG_DISARM_REQUIRED,
         "BUY hard SL exit qualifies even without a second historical order record");
   facts.stop=110.352;
   Check(VGDisarmDecision(true,true,-4.75,VGStopAttribution(facts,110.352,0.001,true))==VG_DISARM_REQUIRED,
         "SELL hard SL exit qualifies even without a second historical order record");
   facts.reason=DEAL_REASON_EXPERT;
   Check(VGStopAttribution(facts,110.352,0.001,true)==VG_STRUCTURAL_UNKNOWN,
         "An expert close requires separate linked intent; matching stop alone cannot disarm");
  }

// Valid synthetic closing basket; the actual production reconciliation seam
// receives terminal/volume facts, not synthetic broker order comments.
void CloseReceiptFixture(VGBasketRecord &record,VGCloseEvidence &proof)
  {
   VGInitFlatRecord(record); ZeroMemory(proof);
   record.identity=77; record.phase=VG_CLOSING; record.planning_policy=ADAPTIVE_17;
   record.requested_policy=ADAPTIVE_17; record.exit_policy=ADAPTIVE; record.profile=0;
   record.regime_filter=true; record.reservation_known=true; record.initial_risk_known=true;
   record.initial_cost_known=true; record.initial_cost_quality=VG_COST_KNOWN;
   record.reserved_risk=10; record.initial_risk=10; record.risk_budget=20; record.loss_cap=20;
   record.initiation_equity=1000; record.risk_percent=2; record.base_lot=0.01;
   record.recovery_offset=2; record.trailing_offset=1; record.structural_max=1;
   record.geometry_entry_cap=1; record.geometry_invalidation_offset=1; record.geometry_metrics_known=true;
   record.geometry_rbr=0.1; record.geometry_nrd=0.2; record.geometry_nsc=0;
   record.geometry_peak_lots=0.01; record.geometry_ase=EMPTY_VALUE;
   record.entry_deviation=2; record.planning_sigma=5;
   record.plan.direction=VG_BUY; record.plan.start=1; record.plan.depth=1;
   record.plan.selected_mask=1; record.plan.invalidation_index=0; record.plan.ladder.count=3;
   record.extended.count=3; record.extended.classified=true; record.extended.tick_size=1;
   record.extended.vwap=100; record.extended.sigma=5;
   for(int j=0;j<VG_EXTENDED_SLOTS;j++) record.extended.slot_index[j]=-1;
   for(int j=0;j<3;j++)
     {
      double price=90+10*j;
      record.plan.ladder.prices[j]=price; record.extended.prices[j]=price;
      record.extended.slot_index[j]=j; record.extended.alias_mask[j]=1<<j;
      record.extended.depth[j]=VG_NEAR;
      record.extended.buy_zone[j]=VGExtendedZone(VG_BUY,price,100,90,110);
      record.extended.sell_zone[j]=VGExtendedZone(VG_SELL,price,100,90,110);
     }
   record.member_count=1; record.ids[0]=42; record.volumes[0]=0.01; record.levels[0]=1;
   record.filled_mask=1; record.executed=1; record.deepest=1; record.reached=1;
   record.close_ticket=101; record.close_identifier=42; record.close_order=201;
   record.close_volume=0.02; record.close_time=1; record.close_tag=1000;
   record.close_retcode=TRADE_RETCODE_DONE_PARTIAL;
   proof.core.origin=77; proof.core.other_ms=900; proof.core.pending_tag=1000;
   proof.core.pending_member=42; proof.core.pending_cause=VG_STRUCTURAL_OTHER;
   proof.pending_response_deal=301;
  }

// Explicit broker-history fake: no account access, order submission or files.
class CVGFixtureCloseHistory : public CVGCloseHistory
  {
public:
   VGCloseHistoryDeal deal;
   VGCloseHistoryOrder order;
   ulong response_id,order_id,tagged_id;
   bool deal_available,order_available;
   void Init()
     {
      ZeroMemory(deal); ZeroMemory(order);
      response_id=301; order_id=201; tagged_id=0;
      deal_available=true; order_available=true;
      deal.member=42; deal.order=201; deal.magic=12345; deal.symbol="FIXTURE";
      deal.entry=DEAL_ENTRY_OUT; deal.type=DEAL_TYPE_SELL;
      deal.reason=DEAL_REASON_EXPERT; deal.time_ms=1001; deal.volume=0.01;
      order.member=42; order.magic=12345; order.symbol="FIXTURE"; order.identity_known=true;
      order.type=ORDER_TYPE_SELL; order.reason=ORDER_REASON_EXPERT;
      order.time_ms=1000; order.state=ORDER_STATE_FILLED; order.initial=0.02; order.remaining=0.01;
     }
   virtual bool ReadDeal(const ulong id,VGCloseHistoryDeal &out)
     { out=deal; return deal_available && id==response_id; }
   virtual bool ReadOrder(const ulong id,VGCloseHistoryOrder &out)
     { out=order; return order_available && id==order_id; }
   virtual ulong TaggedOrder(const VGBasketRecord &record,const string symbol,const ulong magic,const datetime now)
     { return tagged_id; }
  };

void CloseResponseReconciliationScenarios()
  {
   VGBasketRecord record; VGCloseEvidence proof; CloseReceiptFixture(record,proof);
   record.close_order=0; record.close_retcode=TRADE_RETCODE_TIMEOUT;
   CVGFixtureCloseHistory history; history.Init();
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==201 &&
         proof.receipts[0].response_deal==301 && proof.receipts[0].cause==VG_STRUCTURAL_OTHER,
         "Timeout partial close resolves from exact owned response deal order without a broker tag");
   // Returned IDs are authoritative: a plausible historical tag cannot rescue
   // missing, foreign, wrong-side or pre-intent response evidence.
   for(int invalid=0;invalid<7;invalid++)
     {
      CloseReceiptFixture(record,proof); record.close_order=0; record.close_retcode=TRADE_RETCODE_TIMEOUT;
      history.Init(); history.tagged_id=201;
      if(invalid==0) history.deal_available=false;
      if(invalid==1) history.deal.member=43;
      if(invalid==2) history.deal.magic=999;
      if(invalid==3) history.deal.symbol="FOREIGN";
      if(invalid==4) history.deal.type=DEAL_TYPE_BUY;
      if(invalid==5) history.deal.time_ms=999;
      if(invalid==6) history.deal.order=0;
      VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history);
      Check(record.close_ticket==101 && record.close_order==0 && proof.receipt_count==0 && proof.pending_response_deal==301,
            "Unverified exact response stays pending despite a matching historical tag: "+IntegerToString(invalid));
     }
   for(int invalid=0;invalid<7;invalid++)
     {
      CloseReceiptFixture(record,proof); record.close_order=0; record.close_retcode=TRADE_RETCODE_TIMEOUT;
      history.Init();
      if(invalid==0) history.order_available=false;
      if(invalid==1) history.order.member=43;
      if(invalid==2) history.order.magic=999;
      if(invalid==3) history.order.symbol="FOREIGN";
      if(invalid==4) history.order.type=ORDER_TYPE_BUY;
      if(invalid==5) history.order.time_ms=999;
      if(invalid==6) history.order.state=ORDER_STATE_PARTIAL;
      VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history);
      Check(record.close_ticket==101 && proof.receipt_count==0 && proof.pending_response_deal==301,
            "Exact response requires owned terminal order evidence for a partial timeout: "+IntegerToString(invalid));
     }
   CloseReceiptFixture(record,proof); record.close_retcode=TRADE_RETCODE_TIMEOUT;
   history.Init(); history.deal.order=202;
   VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history);
   Check(record.close_ticket==101 && proof.receipt_count==0 && proof.receipt_overflow,
         "Conflicting exact response order and deal retain the unproven request");
   CloseReceiptFixture(record,proof); record.close_retcode=TRADE_RETCODE_TIMEOUT;
   history.Init(); history.deal.member=43; history.tagged_id=201;
   VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history);
   Check(record.close_ticket==101 && record.close_order==201 && proof.receipt_count==0 &&
         proof.core.pending_member==42 && proof.core.pending_tag==1000 && proof.pending_response_deal==301,
         "Owned terminal response order cannot retire a close with a contradictory response deal member");
   for(int invalid=0;invalid<8;invalid++)
     {
      CloseReceiptFixture(record,proof); record.close_retcode=TRADE_RETCODE_TIMEOUT;
      history.Init(); history.tagged_id=201;
      if(invalid==0) history.deal.magic=999;
      if(invalid==1) history.deal.symbol="FOREIGN";
      if(invalid==2) history.deal.type=DEAL_TYPE_BUY;
      if(invalid==3) history.deal.time_ms=999;
      if(invalid==4) history.deal.entry=DEAL_ENTRY_IN;
      if(invalid==5) history.deal.reason=DEAL_REASON_CLIENT;
      if(invalid==6) history.deal.volume=0.0;
      if(invalid==7) history.deal.volume=EMPTY_VALUE;
      VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history);
      Check(record.close_ticket==101 && record.close_order==201 && proof.receipt_count==0 &&
            proof.core.pending_member==42 && proof.core.pending_tag==1000 && proof.pending_response_deal==301,
            "Owned terminal response order cannot override contradictory response deal facts: "+IntegerToString(invalid));
     }
   CloseReceiptFixture(record,proof); record.close_retcode=TRADE_RETCODE_TIMEOUT;
   history.Init(); history.deal_available=false; history.tagged_id=202;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==201 &&
         proof.receipts[0].response_deal==0 && !proof.receipt_overflow,
         "Owned terminal response order resolves with only verified linkage when response deal history is unavailable");
   CloseReceiptFixture(record,proof); record.close_retcode=TRADE_RETCODE_TIMEOUT;
   history.Init(); history.deal.order=0;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==201 &&
         proof.receipts[0].response_deal==301 && !proof.receipt_overflow,
         "Verified response deal without order metadata remains consistent with the owned terminal response order");
   for(int flat=0;flat<2;flat++)
     {
      CloseReceiptFixture(record,proof); record.close_order=0;
      record.close_retcode=flat==0 ? TRADE_RETCODE_DONE_PARTIAL : TRADE_RETCODE_TIMEOUT;
      history.Init(); history.deal_available=false; history.tagged_id=201;
      Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,flat==0 ? 0.01 : 0.0,true,history) &&
            record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==0 &&
            proof.receipts[0].response_deal==301 && !proof.receipt_overflow,
            "Captured response ID remains for downstream validation on established DONE or flat resolution: "+IntegerToString(flat));
     }
   CloseReceiptFixture(record,proof); record.close_order=0; proof.pending_response_deal=0;
   record.close_retcode=TRADE_RETCODE_TIMEOUT; history.Init(); history.tagged_id=201;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==201,
         "Unique owned tag recovers a partial timeout only with both response IDs absent");
   CloseReceiptFixture(record,proof); record.close_order=0; record.close_retcode=TRADE_RETCODE_DONE_PARTIAL;
   history.Init(); history.deal.order=0;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].response_deal==301,
         "Confirmed partial response retains the existing direct deal without order resolution path");
   CloseReceiptFixture(record,proof); record.close_order=0; record.close_retcode=TRADE_RETCODE_TIMEOUT;
   history.Init(); history.deal.order=0;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.0,true,history) && record.close_ticket==0,
         "Confirmed flat exit retains the existing complete close resolution path");
   CloseReceiptFixture(record,proof); record.close_order=0; record.close_retcode=TRADE_RETCODE_TIMEOUT;
   history.Init(); history.order_available=false;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.0,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==0 && proof.receipts[0].response_deal==301,
         "Confirmed flat close keeps exact deal proof when its derived order is unavailable");
   CloseReceiptFixture(record,proof); record.close_order=0; record.close_retcode=TRADE_RETCODE_DONE_PARTIAL;
   history.Init(); history.order_available=false;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==0 && proof.receipts[0].response_deal==301,
         "Confirmed partial close keeps exact deal proof when its derived order is unavailable");
   CloseReceiptFixture(record,proof); proof.pending_response_deal=0; record.close_retcode=TRADE_RETCODE_TIMEOUT;
   history.Init();
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) &&
         record.close_ticket==0 && proof.receipt_count==1 && proof.receipts[0].order==201,
         "Exact owned response order resolves without response deal or broker comment");
   CloseReceiptFixture(record,proof); record.close_retcode=TRADE_RETCODE_TIMEOUT; history.Init();
   record.planning_policy=LEGACY_PLAN; proof.core.pending_cause=VG_STRUCTURAL_UNKNOWN; proof.pending_response_deal=0;
   history.order.identity_known=false;
   Check(VGReconcileCloseRequest(record,proof,"FIXTURE",12345,2,0.01,true,history) && record.close_ticket==0,
         "Legacy terminal close resolution does not acquire new provenance requirements");
  }

// Write the historical schema-9 layout, not the current writer's new layout.
bool WriteV9CloseFixture(const string path,const ulong scope,const VGBasketRecord &record,const VGCloseEvidenceV9 &old)
  {
   VGMemoryHeader header; ZeroMemory(header); header.schema=9; header.scope=scope;
   header.generation=1; header.last_identity=record.identity;
   const int handle=FileOpen(path,FILE_BIN|FILE_WRITE);
   if(handle==INVALID_HANDLE) return false;
   bool ok=FileWriteStruct(handle,header)==sizeof(header) && FileWriteStruct(handle,record)==sizeof(record) &&
           FileWriteStruct(handle,old)==sizeof(old);
   FileFlush(handle); FileClose(handle);
   VGMemorySeal seal; ZeroMemory(seal); seal.schema=9; seal.scope=scope; seal.generation=1;
   seal.length=sizeof(header)+sizeof(record)+sizeof(old);
   if(!ok || !VGMemoryDigest(path,0,0,seal.length,seal.digest) ||
      !VGMemoryDigest(path,0,sizeof(header),sizeof(record),seal.basket_digest)) return false;
   const int marker=FileOpen(path+".seal",FILE_BIN|FILE_WRITE);
   if(marker==INVALID_HANDLE) return false;
   ok=FileWriteStruct(marker,seal)==sizeof(seal); FileFlush(marker); FileClose(marker);
   return ok;
  }

void CloseReceiptScenarios()
  {
   VGBasketRecord record; VGCloseEvidence proof; CloseReceiptFixture(record,proof);
   Check(VGValidateBasketRecord(record) && VGValidateCloseEvidence(record,proof),"Valid closing fixture has owned pending monetary intent");
   Check(!VGFinishCloseReconciliation(record,proof,0.01,false) && record.close_ticket==101 && proof.receipt_count==0,
         "Unresolved close retains request and cannot manufacture receipt");
   const bool resolved=VGCloseResolved(true,true,0.02,0.01,0.01,true,TRADE_RETCODE_DONE_PARTIAL);
   Check(resolved && VGFinishCloseReconciliation(record,proof,0.01,resolved) && record.close_ticket==0 &&
         proof.receipt_count==1 && proof.core.pending_tag==0 && VGValidateCloseEvidence(record,proof),
         "Resolved partial monetary close retains exact provenance before clearing the pending request");
   VGClosureDeal facts; ZeroMemory(facts); facts.reason=DEAL_REASON_EXPERT; facts.type=DEAL_TYPE_SELL;
   facts.order=201; facts.time_ms=1001;
   Check(VGDisarmDecision(true,true,-9.0,VGReceiptAttribution(proof,42,301,facts,VG_BUY))==VG_DISARM_SKIP &&
         VGReceiptAttribution(proof,42,302,facts,VG_BUY)==VG_STRUCTURAL_OTHER,
         "Owned response order links all matching partial exit deals without historical comment");
   Check(VGReceiptAttribution(proof,43,301,facts,VG_BUY)==VG_STRUCTURAL_UNKNOWN &&
         VGReceiptAttribution(proof,42,301,facts,VG_SELL)==VG_STRUCTURAL_UNKNOWN,
         "Wrong member or side cannot borrow a close receipt");
   facts.order=999;
   Check(VGReceiptAttribution(proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_UNKNOWN &&
         VGReceiptAttribution(proof,42,303,facts,VG_BUY)==VG_STRUCTURAL_UNKNOWN,
         "Conflicting or unrelated order remains unresolved");
   facts.order=0;
   Check(VGReceiptAttribution(proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_OTHER &&
         VGReceiptAttribution(proof,42,302,facts,VG_BUY)==VG_STRUCTURAL_UNKNOWN,
         "Direct response deal can link without order but cannot claim other deals");
   facts.order=201; facts.time_ms=999;
   Check(VGReceiptAttribution(proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_UNKNOWN,"Exit before durable intent cannot be attributed");
   Check(!VGFinishCloseReconciliation(record,proof,0.01,true) && proof.receipt_count==1,"Retired request cannot duplicate its receipt");
   // A later verified structural close must not relabel the earlier monetary partial.
   proof.core.trigger_ms=2000; proof.core.trigger_quote=90;
   record.close_ticket=102; record.close_identifier=42; record.close_order=202;
   record.close_volume=0.01; record.close_time=2; record.close_tag=2000; record.close_retcode=TRADE_RETCODE_DONE;
   proof.core.pending_tag=2000; proof.core.pending_member=42; proof.core.pending_cause=VG_STRUCTURAL_INTENT;
   proof.pending_response_deal=303; record.volumes[0]=0;
   Check(VGFinishCloseReconciliation(record,proof,0.0,true) && proof.receipt_count==2 && VGValidateCloseEvidence(record,proof),
         "Mixed partial monetary and hard close provenance survives separately");
   facts.order=202; facts.time_ms=2001;
   Check(VGDisarmDecision(true,true,-10.0,VGReceiptAttribution(proof,42,303,facts,VG_BUY))==VG_DISARM_REQUIRED,
         "Verified hard close receipt authorizes structural disarm only after flat negative ledger");
   facts.order=201; facts.time_ms=1001;
   Check(VGReceiptAttribution(proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_OTHER,
         "Later hard trigger cannot relabel a prior nonstructural request");
   const string path=StringFormat("VG_QA2_test_%I64d_%I64u.bin",ChartID(),GetTickCount64());
   VGStructuralMemory memory,restored; ZeroMemory(memory); ZeroMemory(restored); memory.last_identity=77;
   VGBasketRecord loaded; VGCloseEvidence read_proof; long generation=0; bool known=false;
   Check(VGSaveMemoryState(path,0,12345,generation,record,memory,proof) &&
         VGLoadMemoryState(path,0,12345,generation,loaded,restored,read_proof,known) && known &&
         read_proof.receipt_count==2 && VGReceiptAttribution(read_proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_OTHER,
         "Real file round trip preserves distinct close evidence after pending slots clear");
   FileDelete(path,0); FileDelete(path+".seal",0); FileDelete(path+".tmp",0); FileDelete(path+".seal.tmp",0);
   CloseReceiptFixture(record,proof);
   Check(WriteV9CloseFixture(path,12345,record,proof.core) &&
         VGLoadMemoryState(path,0,12345,generation,loaded,restored,read_proof,known) && known && generation==1 &&
         loaded.close_ticket==101 && read_proof.core.pending_tag==1000 && read_proof.receipt_count==0 && read_proof.legacy_unlinked,
         "Historical schema-9 pending state restores without invented response deal");
   Check(VGFinishCloseReconciliation(loaded,read_proof,0.01,true) &&
         VGSaveMemoryState(path,0,12345,generation,loaded,restored,read_proof) && generation==2 &&
         VGLoadMemoryState(path,0,12345,generation,loaded,restored,read_proof,known) && known &&
         read_proof.receipt_count==1 && VGReceiptAttribution(read_proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_OTHER,
         "Migration commits schema 10 with old pending order provenance intact");
   FileDelete(path,0); FileDelete(path+".seal",0); FileDelete(path+".tmp",0); FileDelete(path+".seal.tmp",0);
   CloseReceiptFixture(record,proof);
   Check(VGFinishCloseReconciliation(record,proof,0.02,true) && proof.receipt_count==0,
         "Terminal no-fill close does not create an execution receipt");
   CloseReceiptFixture(record,proof); record.close_order=0; proof.pending_response_deal=0;
   Check(VGFinishCloseReconciliation(record,proof,0.01,true) &&
         VGReceiptAttribution(proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_UNKNOWN &&
         VGReceiptAttribution(proof,42,301,facts,VG_BUY,999)==VG_STRUCTURAL_UNKNOWN &&
         VGReceiptAttribution(proof,42,301,facts,VG_BUY,1000)==VG_STRUCTURAL_OTHER,
         "Missing response IDs require an exact unique verified historical request tag");
   CloseReceiptFixture(record,proof);
   proof.receipt_count=VG_CLOSE_RECEIPT_CAPACITY;
   for(int j=0;j<VG_CLOSE_RECEIPT_CAPACITY;j++)
     {
      proof.receipts[j].member=42; proof.receipts[j].order=(ulong)(1000+j);
      proof.receipts[j].response_deal=(ulong)(2000+j); proof.receipts[j].tag=3000+j;
      proof.receipts[j].cause=VG_STRUCTURAL_OTHER;
     }
   Check(VGFinishCloseReconciliation(record,proof,0.01,true) && proof.receipt_overflow && record.close_ticket==0 &&
         proof.receipt_count==VG_CLOSE_RECEIPT_CAPACITY && VGValidateCloseEvidence(record,proof) &&
         VGReceiptAttribution(proof,42,301,facts,VG_BUY)==VG_STRUCTURAL_UNKNOWN,
         "Receipt capacity preserves prior evidence and fails closed without retaining a resolved close request");
  }

void AdaptiveAdditionGateScenarios()
  {
   VGVWAPSnapshot macro; ZeroMemory(macro); macro.valid=true; macro.value=100.0;
   Check(VGMacroRelation(VG_BUY,101,102,macro)==VG_MACRO_ALIGNED &&
         VGMacroRelation(VG_BUY,98,99,macro)==VG_MACRO_OPPOSITE &&
         VGMacroRelation(VG_SELL,101,102,macro)==VG_MACRO_OPPOSITE &&
         VGMacroRelation(VG_SELL,98,99,macro)==VG_MACRO_ALIGNED,
         "Aligned and opposite Macro classified relative to frozen direction");
   Check(VGAdaptiveAdditionPermission(VG_MACRO_ALIGNED,true) && VGAdaptiveAdditionPermission(VG_MACRO_OPPOSITE,true) &&
         !VGAdaptiveAdditionPermission(VG_MACRO_ALIGNED,false) && !VGAdaptiveAdditionPermission(VG_MACRO_OPPOSITE,false),
         "Only known allowed directional regime permits valid aligned or opposite Macro");
   Check(VGMacroRelation(VG_BUY,99,101,macro)==VG_MACRO_NEUTRAL &&
         !VGAdaptiveAdditionPermission(VG_MACRO_NEUTRAL,true) && !VGAdaptiveAdditionPermission(VG_MACRO_INVALID,true),
         "Exact Macro equality and invalid data still pause additions");
   macro.valid=false;
   Check(VGMacroRelation(VG_BUY,98,99,macro)==VG_MACRO_INVALID &&
         VGMacroRelation(VG_SELL,101,100,macro)==VG_MACRO_INVALID,
         "Missing Macro cannot be treated as opposite alignment");
   MqlTick tick,fresh; ZeroMemory(tick); tick.bid=98; tick.ask=99; tick.time=120; tick.time_msc=120000;
   fresh=tick; fresh.time=121; fresh.time_msc=121000;
   Check(VGAdditionQuoteCurrent(tick,fresh),"Unchanged executable quote within same closed M1 observation remains current");
   fresh.time=180; fresh.time_msc=180000;
   Check(!VGAdditionQuoteCurrent(tick,fresh),"New M1 anchor needs a new synchronized addition decision");
   fresh=tick; fresh.ask=99.1;
   Check(!VGAdditionQuoteCurrent(tick,fresh),"Changed executable quote cannot replay selected addition at send");
  }

void ExtendedPlanningScenarios()
  {
   double budget;
   Check(VGAdaptiveBudget(1000.0,1200.0,1.0,0.0,budget) && budget==10.0,
         "Floating profit cannot increase new basket risk base above balance");
   Check(VGAdaptiveBudget(1000.0,800.0,1.0,5.0,budget) && budget==5.0,
         "Equity contraction and absolute cap both constrain budget");
   CVGTestPlanningMarket market;
   VGPlanningContext c; ZeroMemory(c);
   c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
   c.base=0.01; c.minimum=0.01; c.maximum=1.0; c.step=0.01;
   c.tick.ask=100.0; c.tick.bid=99.0; c.tick_size=1.0; c.free_margin=1000.0; c.recovery_offset=2;
   VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=5; ladder.classified=true; ladder.sigma=5.0;
   for(int i=0;i<5;i++) { ladder.prices[i]=80.0+10.0*i; ladder.buy_zone[i]=VG_DEEP; }
   VGConfig config; ZeroMemory(config); config.max_grid_entries=8; config.recovery_offset=2; config.invalidation_offset=1;
   VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=2; signal.pivot=100.0;
   VGPlan plan;
   Check(VGBuildExtendedPlan(ladder,signal,config,3,plan) && plan.depth==2 && VGInvalidation(plan)==80.0 &&
         !VGBuildExtendedPlan(ladder,signal,config,5,plan),"Distinct real invalidation cannot be consumed by entry selection");
   VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
   Check(VGSelectExtendedPlan(market,c,ladder,signal,config,30.0,selected,frontier,report) &&
         report.complete && report.expected==4 && report.evaluated==2 && report.pruned==2 && report.unvisited==0 &&
         selected.plan.selected_mask==3 && selected.expected==2 && MathAbs(selected.loss-30.0)<1e-8,
         "Exact small opportunity evaluates both feasible masks and both structurally pruned masks");
   Check(VGSelectExtendedPlan(market,c,ladder,signal,config,10.0,selected,frontier,report) &&
         selected.plan.selected_mask==1 && selected.ase==EMPTY_VALUE,
         "Feasible singleton remains selectable when larger plan breaches budget");
   c.cost_bootstrap=true; c.base=0.1;
   Check(VGSelectExtendedPlan(market,c,ladder,signal,config,30.0,selected,frontier,report) &&
         report.complete && report.expected==1 && selected.plan.selected_mask==1 &&
         MathAbs(selected.next_volume-0.01)<1e-9 && MathAbs(selected.loss-10.0)<1e-8,
         "Provisional search uses minimum-volume singleton even with larger configured base");
   Check(!VGSelectExtendedPlan(market,c,ladder,signal,config,9.0,selected,frontier,report),
         "Bootstrap cannot bypass risk budget even at minimum volume");
   c.base=0.01;
   VGBuildExtendedPlan(ladder,signal,config,3,plan);
   Check(!VGEvaluatePlan(market,c,plan,1,100.0,false,selected),"Provisional pre-send revalidation rejects multis");
   c.cost_bootstrap=false;
   Check(VGSelectExtendedPlan(market,c,ladder,signal,config,30.0,selected,frontier,report) && selected.plan.selected_mask==3,
         "Subsequent observed-cost basket returns to full search");
   c.costs_known=false;
   Check(!VGSelectExtendedPlan(market,c,ladder,signal,config,30.0,selected,frontier,report) && !report.complete,
         "Unknown planning costs cannot produce an extended winner");
   VGBasketRecordV7 old; ZeroMemory(old); old.schema=7; old.phase=VG_FLAT;
   old.exit_policy=STRUCTURAL; old.planning_policy=LEGACY_PLAN; old.requested_policy=LEGACY_PLAN;
   VGBasketRecord upgraded;
   Check(VGMigrateBasketV7(old,upgraded) && upgraded.schema==8 && upgraded.profile==-1 && !upgraded.reservation_known,
         "V7 migration does not invent profile or reservation data");
  }

// Expectations from the independent existing irregular_full oracle:
// eight feasible masks, mask 11 dominated, winner 9. Sampling is mask-ordered.
void ResearchCandidateScenarios()
  {
   CVGTestPlanningMarket market;
   VGPlanningContext c; ZeroMemory(c);
   c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
   c.base=0.01; c.minimum=0.01; c.maximum=1.0; c.step=0.01;
   c.tick.ask=100; c.tick.bid=99; c.tick_size=1; c.free_margin=1000; c.recovery_offset=2;
   VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
   double prices[7]={70,78,87,94,100,109,122};
   for(int i=0;i<7;i++) { ladder.prices[i]=prices[i]; ladder.buy_zone[i]=VG_DEEP; }
   VGConfig config; ZeroMemory(config); config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
   VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100;
   VGPlanResult winner,control; VGPlanResult frontier[],control_frontier[]; VGExtendedSearchReport report,control_report;
   VGResearchUniverse universe;
   const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,95,winner,frontier,report,true,universe);
   Check(found && report.complete && report.feasible==8 && report.frontier_count==7 && universe.complete && universe.count==6,
         "Research universe accounts for full search without retaining every feasible mask");
   int masks[6]={9,1,11,3,7,15};
   bool exact=universe.count==6;
   for(int i=0;i<universe.count && i<6;i++)
      exact=exact && VGPlanMask(universe.items[i].plan)==masks[i] && universe.on_frontier[i]==(i!=2);
   Check(exact,"Deterministic sample includes incumbent, singleton and a dominated alternative");
   Check(VGSelectExtendedPlan(market,c,ladder,signal,config,95,control,control_frontier,control_report) &&
         VGPlanMask(winner.plan)==9 && VGPlanMask(control.plan)==9 && report.feasible==control_report.feasible &&
         report.frontier_count==control_report.frontier_count && winner.loss==control.loss,
         "Research observation does not alter incumbent selection");
   c.cost_bootstrap=true; c.base=0.03;
   Check(VGSelectExtendedPlan(market,c,ladder,signal,config,20,winner,frontier,report,true,universe) &&
         universe.complete && universe.count==1 && VGPlanMask(universe.items[0].plan)==1 &&
         MathAbs(universe.items[0].next_volume-0.01)<1e-9,"Provisional cost search exposes only its feasible singleton");
   c.cost_bootstrap=false; c.base=0.01;
   Check(!VGSelectExtendedPlan(market,c,ladder,signal,config,5,winner,frontier,report,true,universe) &&
         universe.complete && universe.count==0,"Complete infeasible search has no actionable geometry");
   c.costs_known=false;
   Check(!VGSelectExtendedPlan(market,c,ladder,signal,config,95,winner,frontier,report,true,universe) &&
         !universe.complete && universe.count==0,"Invalid search cannot expose a stale sample");
  }

// Independent linear $1 per price unit per 0.01 lot, executable quote fills.
class CVGReplayTestProjection : public CVGExitProjection
  {
protected:
   virtual bool GrossProfit(const VGExposure &leg,const double price,double &gross)
     { gross=(double)direction*(price-leg.price)*leg.volume*100.0; return true; }
  };
void GeometryReplayScenarios()
  {
   CVGTestPlanningMarket market; CVGReplayTestProjection projection;
   VGPlanningContext c; ZeroMemory(c); c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
   c.base=0.01; c.minimum=0.01; c.maximum=1; c.step=0.01; c.tick_size=1; c.free_margin=1000; c.recovery_offset=2;
   c.tick.time=3600; c.tick.time_msc=3600000; c.tick.bid=99; c.tick.ask=100;
   VGPlanResult candidate; ZeroMemory(candidate); candidate.complete=true; candidate.status=VG_PLAN_FEASIBLE;
   candidate.next_volume=0.01; candidate.loss=10; candidate.plan.direction=VG_BUY; candidate.plan.start=2;
   candidate.plan.depth=1; candidate.plan.selected_mask=1; candidate.plan.invalidation_index=1; candidate.plan.ladder.count=5;
   for(int i=0;i<5;i++) candidate.plan.ladder.prices[i]=80+10*i;
   VGGeometryReplay r; VGExitMarket m; ZeroMemory(m); m.tick_size=1; m.stops=1;
   Check(VGGeometryBegin(r,1,c,candidate,10,40,50,7200000,VG_COST_KNOWN),"Geometry replay begins with observed executable initial quote");
   MqlTick tick=c.tick; tick.time++; tick.time_msc+=1000; tick.bid=89; tick.ask=90;
   VGGeometryStep(market,projection,r,tick,m,true);
   Check(r.status==VG_GEOMETRY_EXIT && r.reason=="INVALIDATION" && r.mark==-11,
         "BUY gap below hard boundary uses observed bid, not the stop price");
   VGGeometryBegin(r,2,c,candidate,10,40,50,7200000,VG_COST_KNOWN);
   tick=c.tick; tick.time++; tick.time_msc+=1000; tick.bid=110; tick.ask=111;
   VGGeometryStep(market,projection,r,tick,m,true);
   Check(r.status==VG_GEOMETRY_OPEN && r.protection.active && r.protection.stop==105,
         "Recovery first arms the existing positive monetary protection");
   tick.time++; tick.time_msc+=1000; tick.bid=104; tick.ask=105;
   VGGeometryStep(market,projection,r,tick,m,true);
   Check(r.status==VG_GEOMETRY_EXIT && r.reason=="PROTECTION" && r.mark==4,
         "Protective exit records actual observed quote, not guaranteed floor");
   candidate.plan.direction=VG_SELL; candidate.plan.invalidation_index=3; c.tick.bid=100; c.tick.ask=101;
   VGGeometryBegin(r,3,c,candidate,10,40,50,7200000,VG_COST_KNOWN);
   tick=c.tick; tick.time++; tick.time_msc+=1000; tick.bid=89; tick.ask=90;
   VGGeometryStep(market,projection,r,tick,m,true);
   Check(r.protection.active && r.protection.stop==95,"SELL recovery mirrors executable ask and protective stop");
   tick.time++; tick.time_msc+=1000; tick.bid=95; tick.ask=96;
   VGGeometryStep(market,projection,r,tick,m,true);
   Check(r.status==VG_GEOMETRY_EXIT && r.mark==4,"SELL protective exit values the observed ask");
   candidate.plan.direction=VG_BUY; candidate.plan.depth=2; candidate.plan.selected_mask=3;
   candidate.plan.invalidation_index=0; candidate.loss=30; c.tick.bid=99; c.tick.ask=100;
   VGGeometryBegin(r,4,c,candidate,30,40,50,7200000,VG_COST_KNOWN);
   tick=c.tick; tick.time++; tick.time_msc+=1000; tick.bid=98; tick.ask=99;
   VGGeometryStep(market,projection,r,tick,m,true);
   tick.time++; tick.time_msc+=1000; tick.bid=89; tick.ask=90;
   VGGeometryStep(market,projection,r,tick,m,true);
   Check(r.status==VG_GEOMETRY_OPEN && r.deepest==2 && r.context.live_count==2 && r.filled_mask==3,
         "Eligible adverse crossing reuses full remaining-plan evaluation and adds the second leg");
   VGGeometryBegin(r,5,c,candidate,30,40,50,7200000,VG_COST_KNOWN);
   tick=c.tick; tick.time++; tick.time_msc+=1000; tick.bid=98; tick.ask=99;
   VGGeometryStep(market,projection,r,tick,m,true);
   tick.time++; tick.time_msc+=1000; tick.bid=89; tick.ask=90;
   VGGeometryStep(market,projection,r,tick,m,false);
   Check(r.context.live_count==1 && r.missed_mask==2,"Closed gate records missed crossing without hypothetical fill");
   VGGeometryBegin(r,6,c,candidate,30,40,50,1000,VG_COST_KNOWN);
   tick=c.tick; tick.time+=2; tick.time_msc+=2000;
   VGGeometryStep(market,projection,r,tick,m,true);
   Check(r.status==VG_GEOMETRY_CENSORED && r.reason=="HORIZON","Unobserved horizon outcome remains censored");
   Check(!VGGeometryBegin(r,7,c,candidate,30,40,50,7200000,VG_COST_PROVISIONAL),"Unverified cost cannot create a usable replay trajectory");
  }

void ExtendedExitScenarios()
  {
   CVGTestExitProjection p; p.direction=VG_BUY; p.origin=100.0; p.rate=10.0; p.charges=0.0;
   VGPlan plan; ZeroMemory(plan); plan.direction=VG_BUY; plan.start=1; plan.depth=1;
   plan.ladder.count=4; plan.ladder.prices[0]=95.0; plan.ladder.prices[1]=100.0;
   plan.ladder.prices[2]=110.0; plan.ladder.prices[3]=120.0; plan.invalidation_index=0;
   VGExitMarket m; m.quote=110.0; m.tick_size=0.25; m.stops=0.25; m.freeze=0.0; m.time_ms=1000;
   VGExitState prior; ZeroMemory(prior); prior.reached=-1; VGExitDecision d;
   VGAdaptiveExit17(p,plan,1,VG_COST_KNOWN,50.0,m,prior,d);
   Check(d.activated && d.next.stop==105.0 && d.target==110.0,"Extended exit activates at nearest positive reference with full monetary floor");
   VGAdaptiveExit17(p,plan,1,VG_COST_PROVISIONAL,50.0,m,prior,d);
   Check(d.fallback && !d.activated,"Provisional costs use positive market-close fallback");
   VGAdaptiveExit17(p,plan,1,VG_COST_UNAVAILABLE,50.0,m,prior,d);
   Check(!d.fallback && !d.activated,"Unavailable net cannot initiate new protection or profit closure");
   prior.active=true; prior.stop=102.0; prior.peak=100.0; prior.reached=2; m.stops=6.0;
   VGAdaptiveExit17(p,plan,1,VG_COST_KNOWN,50.0,m,prior,d);
   Check(!d.advanced && d.next.stop==102.0,"Extended monetary lock rejects partial improvement below desired floor");
   m.quote=150.0; m.stops=0.25;
   VGAdaptiveExit17(p,plan,1,VG_COST_KNOWN,50.0,m,prior,d);
   Check(d.advanced && d.next.stop==125.0 && d.next.reached==3 && d.structural==110.0,
         "Real structural trailing stops at last reference while money lock can progress");
  }

class CVGTestNativeExitProjection : public CVGExitProjection
  {
public:
   double conversion;

   virtual bool ProfitBasis(VGProfitBasis &basis)
     { ZeroMemory(basis); return false; }

protected:
   virtual bool GrossProfit(const VGExposure &leg,const double price,double &gross)
     {
      gross=(double)direction*(price-leg.price)*leg.volume*conversion;
      return VGValidNumber(gross);
     }
  };

class CVGTestStableExitProjection : public CVGTestNativeExitProjection
  {
public:
   int calls;
   bool basis_available,fail_profit;
   VGProfitBasis basis;

   virtual bool ProfitBasis(VGProfitBasis &out)
     { out=basis; return basis_available; }

protected:
   virtual bool GrossProfit(const VGExposure &leg,const double price,double &gross)
     {
      calls++;
      if(fail_profit) return false;
      return CVGTestNativeExitProjection::GrossProfit(leg,price,gross);
     }
  };

void ActivationTargetReuseScenarios()
  {
   CVGTestStableExitProjection p;
   p.symbol="XAUUSD"; p.direction=VG_BUY; p.ledger=-40.0; p.cost=5.0; p.count=1;
   p.conversion=6.0; p.calls=0; p.basis_available=true; p.fail_profit=false;
   p.basis.mode=SYMBOL_CALC_MODE_CFD; p.basis.contract_size=6.0;
   p.basis.tick_size=0.01; p.basis.volume_min=0.01; p.basis.volume_max=100.0; p.basis.volume_step=0.01;
   p.basis.account_currency="USD"; p.basis.profit_currency="USD";
   ZeroMemory(p.legs[0]);
   p.legs[0].identifier=1; p.legs[0].volume=1.0; p.legs[0].price=100.0; p.legs[0].swap=-5.0;
   VGPlan plan; ZeroMemory(plan); plan.direction=VG_BUY; plan.start=1; plan.depth=1;
   plan.ladder.count=4; plan.ladder.prices[0]=95.0; plan.ladder.prices[1]=100.0;
   plan.ladder.prices[2]=110.0; plan.ladder.prices[3]=120.0; plan.invalidation_index=0;
   CVGActivationTarget17 target; target.Reset();
   target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_READY && target.Price()==110.0 && p.calls==1,
         "Stable account-currency target starts with native valuation");
   target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_READY && target.Price()==110.0 && p.calls==1,
         "Unchanged eligible target reuses exact native valuation across ticks");

   // Floating account P/L and broker protection do not change frozen-price
   // gross profit. They must not turn the target scan back into per-tick work.
   p.legs[0].profit=123.0; p.legs[0].stop=95.0;
   target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Price()==110.0 && p.calls==1,
         "Current floating profit and broker stop preserve eligible reference reuse");

   const string changes[]={"ledger","exit cost","swap","volume","entry price","exposure count",
      "frozen reference","symbol","position identity","basket identity","cost quality",
      "calculation mode","contract size","tick size","minimum volume","maximum volume",
      "volume step","matching currencies","exact ledger change","frozen origin","deepest level"};
   for(int scenario=0;scenario<ArraySize(changes);scenario++)
     {
      p.symbol="XAUUSD"; p.ledger=-40.0; p.cost=5.0; p.count=1; p.calls=0;
      p.basis.mode=SYMBOL_CALC_MODE_CFD; p.basis.contract_size=6.0;
      p.basis.tick_size=0.01; p.basis.volume_min=0.01; p.basis.volume_max=100.0; p.basis.volume_step=0.01;
      p.basis.account_currency="USD"; p.basis.profit_currency="USD";
      p.legs[0].identifier=1; p.legs[0].volume=1.0; p.legs[0].price=100.0; p.legs[0].swap=-5.0;
      plan.start=1; plan.depth=1; plan.ladder.prices[2]=110.0;
      target.Reset(); target.Refresh(p,plan,1,VG_COST_KNOWN,42);
      double expected=110.0;
      long identity=42; int deepest=1; VG_COST_QUALITY quality=VG_COST_KNOWN;
      switch(scenario)
        {
         case 0: p.ledger=-70.0; expected=120.0; break;
         case 1: p.cost=35.0; expected=120.0; break;
         case 2: p.legs[0].swap=-35.0; expected=120.0; break;
         case 3: p.legs[0].volume=0.5; expected=120.0; break;
         case 4: p.legs[0].price=105.0; expected=120.0; break;
         case 5: p.count=2; p.legs[1]=p.legs[0]; p.legs[1].identifier=2;
                 p.legs[1].price=120.0; p.legs[1].swap=0.0; expected=120.0; break;
         case 6: plan.ladder.prices[2]=105.0; expected=120.0; break;
         case 7: p.symbol="OTHER"; break;
         case 8: p.legs[0].identifier=2; break;
         case 9: identity=43; break;
         case 10: quality=VG_COST_PROVISIONAL; break;
         case 11: p.basis.mode=SYMBOL_CALC_MODE_CFDLEVERAGE; break;
         case 12: p.basis.contract_size=12.0; break;
         case 13: p.basis.tick_size=0.1; break;
         case 14: p.basis.volume_min=0.1; break;
         case 15: p.basis.volume_max=50.0; break;
         case 16: p.basis.volume_step=0.1; break;
         case 17: p.basis.account_currency="EUR"; p.basis.profit_currency="EUR"; break;
         case 18: p.ledger=-40.0000000001; break;
         case 19: plan.start=2; expected=120.0; break;
         case 20: plan.depth=2; deepest=2; break;
        }
      target.Refresh(p,plan,deepest,quality,identity);
      Check(target.Status()==VG_TARGET_READY && target.Price()==expected && p.calls>1,
            "Reference reuse invalidates changed "+changes[scenario]);
     }

   // A supported symbol mode alone is insufficient when conversion floats.
   p.count=1; p.ledger=-40.0; p.basis.account_currency="EUR"; p.basis.profit_currency="USD";
   plan.depth=1; plan.start=1; target.Reset(); p.calls=0;
   p.conversion=2.0; target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_NONE && p.calls==2,
         "Cross-currency scan initially has no profitable reference");
   p.conversion=3.0; target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_READY && target.Price()==120.0 && p.calls==4,
         "Moving conversion revalues no-target state to farther reference");
   p.conversion=6.0; target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Price()==110.0 && p.calls==5,
         "Moving conversion replaces farther reference with nearest positive reference");

   p.basis.account_currency="USD";
   p.conversion=2.0; target.Reset(); p.calls=0;
   target.Refresh(p,plan,1,VG_COST_KNOWN,42); target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_NONE && p.calls==2,
         "Unchanged eligible no-positive-reference result reuses successful native scan");
   p.conversion=6.0;
   const long supported[]={SYMBOL_CALC_MODE_FOREX,SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE,SYMBOL_CALC_MODE_CFDLEVERAGE};
   for(int mode=0;mode<ArraySize(supported);mode++)
     {
      p.basis.mode=supported[mode]; target.Reset(); p.calls=0;
      target.Refresh(p,plan,1,VG_COST_KNOWN,42); target.Refresh(p,plan,1,VG_COST_KNOWN,42);
      Check(target.Price()==110.0 && p.calls==1,
            "Documented same-currency mode reuses native scan: "+IntegerToString(supported[mode]));
     }
   p.basis.mode=SYMBOL_CALC_MODE_FUTURES; target.Reset(); p.calls=0;
   target.Refresh(p,plan,1,VG_COST_KNOWN,42); target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Price()==110.0 && p.calls==2,"Unsupported calculation mode keeps current native valuation");
   p.basis.mode=SYMBOL_CALC_MODE_CFD; p.basis.contract_size=0.0; target.Reset(); p.calls=0;
   target.Refresh(p,plan,1,VG_COST_KNOWN,42); target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(p.calls==2,"Invalid contract specification cannot authorize reference reuse");
   p.basis.contract_size=6.0; p.basis_available=false; target.Reset(); p.calls=0;
   target.Refresh(p,plan,1,VG_COST_KNOWN,42); target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(p.calls==2,"Failed specification read keeps current native valuation");
   p.basis_available=true; p.fail_profit=true; target.Reset();
   target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_UNAVAILABLE,"Failed native profit remains unavailable");
   p.fail_profit=false; target.Refresh(p,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_READY && target.Price()==110.0,
         "Failed native result is retried with unchanged inputs");
   target.Refresh(p,plan,1,VG_COST_UNAVAILABLE,42);
   Check(target.Status()==VG_TARGET_UNAVAILABLE && target.Price()==EMPTY_VALUE,
         "Unavailable costs clear previously reusable reference");
  }

void ActivationTargetValuationScenarios()
  {
   CVGTestNativeExitProjection projection;
   projection.direction=VG_BUY; projection.ledger=-40.0; projection.cost=5.0; projection.count=1;
   ZeroMemory(projection.legs[0]);
   projection.legs[0].identifier=1; projection.legs[0].volume=1.0;
   projection.legs[0].price=100.0; projection.legs[0].swap=-5.0;
   VGPlan plan; ZeroMemory(plan); plan.direction=VG_BUY; plan.start=1; plan.depth=1;
   plan.ladder.count=4; plan.ladder.prices[0]=95.0; plan.ladder.prices[1]=100.0;
   plan.ladder.prices[2]=110.0; plan.ladder.prices[3]=120.0; plan.invalidation_index=0;
   CVGActivationTarget17 target;
   target.Reset();
   // The fixed ledger, exit cost and swap subtract 50 at either reference.
   projection.conversion=2.0;
   target.Refresh(projection,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_NONE && target.Price()==EMPTY_VALUE,
         "BUY account valuation initially leaves both frozen references nonpositive");
   projection.conversion=6.0;
   target.Refresh(projection,plan,1,VG_COST_KNOWN,42);
   Check(target.Status()==VG_TARGET_READY && target.Price()==110.0,
         "BUY account valuation finds nearest positive reference after no target");

   projection.direction=VG_SELL; plan.direction=VG_SELL; plan.start=2; plan.invalidation_index=3;
   plan.ladder.prices[0]=80.0; plan.ladder.prices[1]=90.0;
   plan.ladder.prices[2]=100.0; plan.ladder.prices[3]=105.0;
   projection.conversion=3.0;
   target.Refresh(projection,plan,1,VG_COST_KNOWN,43);
   Check(target.Status()==VG_TARGET_READY && target.Price()==80.0,
         "SELL account valuation initially qualifies only the farther reference");
   projection.conversion=6.0;
   target.Refresh(projection,plan,1,VG_COST_KNOWN,43);
   Check(target.Status()==VG_TARGET_READY && target.Price()==90.0,
         "SELL account valuation replaces a farther target with the nearest positive reference");
  }

void CostEvidenceScenarios()
  {
   VGCostEvidence e;
   double entry,exit_rate;
   Check(VGParseCostEvidence("VG_COST_V1;XAUUSD;TestServer;USD;100;300;90;2.5;3.75;fixture",e) &&
         VGCostEvidenceRates(e,"XAUUSD","TestServer","USD",100,entry,exit_rate) && entry==2.5 && exit_rate==3.75,
         "Scoped explicit cost evidence retains independent entry and exit estimates at valid start");
   Check(!VGCostEvidenceRates(e,"XAUUSD","TestServer","USD",99,entry,exit_rate) &&
         !VGCostEvidenceRates(e,"XAUUSD","TestServer","USD",300,entry,exit_rate) &&
         !VGCostEvidenceRates(e,"XAUUSD","OtherServer","USD",200,entry,exit_rate) &&
         !VGCostEvidenceRates(e,"XAUUSD","TestServer","EUR",200,entry,exit_rate),
         "Evidence is neither future-dated, expired nor transferable across scopes");
   Check(!VGParseCostEvidence("VG_COST_V1;XAUUSD;TestServer;USD;100;300;101;0;0;fixture",e) &&
         !VGParseCostEvidence("VG_COST_V1;XAUUSD;TestServer;USD;100;300;90;bad;0;fixture",e),
         "Invalid evidence does not fabricate a zero cost");
   Check(VGParseCostEvidence("VG_COST_V1;XAUUSD;TestServer;USD;100;300;90;0;0;explicit-zero-fixture",e) &&
         VGCostEvidenceRates(e,"XAUUSD","TestServer","USD",200,entry,exit_rate) && entry==0.0 && exit_rate==0.0,
         "Explicit scoped zero charge differs from missing evidence");
  }

// Independent arithmetic and decision vectors for the approved cost amendment.
void AdaptiveCostScenarios()
  {
   VGCostObservations obs; ZeroMemory(obs);
   double entry,exit_rate;
   VG_COST_QUALITY quality;
   string source;
   VGResolveCostModel(true,obs,false,0.0,0.0,entry,exit_rate,quality,source);
   Check(quality==VG_COST_PROVISIONAL && entry==0.0 && exit_rate==0.0 && source=="NO_OBSERVATIONS",
         "Successful empty history permits provisional, not observed zero");
   VGResolveCostModel(false,obs,true,2.0,3.0,entry,exit_rate,quality,source);
   Check(quality==VG_COST_UNAVAILABLE,"Unreadable history is not a cold-start zero even with tariff");
   Check(VGObserveCost(obs,true,0.5,-4.0,0.0),"Paid entry observation is accepted");
   VGResolveCostModel(true,obs,false,0.0,0.0,entry,exit_rate,quality,source);
   Check(quality==VG_COST_PROVISIONAL && entry==8.0 && exit_rate==8.0 && source=="ONE_SIDED_HISTORY",
         "One-sided history estimates missing side conservatively");
   Check(VGObserveCost(obs,false,0.5,0.0,0.0),"Explicit zero exit is an observation");
   VGResolveCostModel(true,obs,false,0.0,0.0,entry,exit_rate,quality,source);
   Check(quality==VG_COST_KNOWN && entry==8.0 && exit_rate==0.0,
         "Prepaid round-turn cost does not get charged again at exit");
   VGResolveCostModel(true,obs,true,9.0,2.0,entry,exit_rate,quality,source);
   Check(quality==VG_COST_KNOWN && entry==9.0 && exit_rate==2.0,"Optional tariff is a separate per-side floor");
   Check(VGObserveCost(obs,false,0.25,-1.0,-0.5) && !VGObserveCost(obs,true,0.0,0.0,0.0) &&
         !VGObserveCost(obs,true,1.0,EMPTY_VALUE,0.0),"Higher exit charges learned; invalid samples rejected");
   VGResolveCostModel(true,obs,false,0.0,0.0,entry,exit_rate,quality,source);
   Check(entry==8.0 && exit_rate==6.0 && quality==VG_COST_KNOWN,"Separate changed rates are reflected");
   ZeroMemory(obs); VGObserveCost(obs,true,1.0,0.0,0.0); VGObserveCost(obs,false,1.0,0.0,0.0);
   VGResolveCostModel(true,obs,false,0.0,0.0,entry,exit_rate,quality,source);
   Check(quality==VG_COST_KNOWN && entry==0.0 && exit_rate==0.0,"Two observed zero sides enable normal planning");
   CVGTestPlanningMarket market;
   VGPlanningContext c; ZeroMemory(c); c.adaptive17=true; c.ledger_known=true; c.costs_known=true;
   c.entry_cost=8.0; c.cost=0.0; c.ledger=-8.0; c.live_count=1;
   c.live[0].volume=1.0; c.live[0].price=100.0;
   VGScenario scenario; ZeroMemory(scenario); scenario.count=1; scenario.volumes[0]=1.0; scenario.entries[0]=100.0;
   double net;
   Check(VGPlanningNet(market,c,VG_BUY,scenario,101.0,net) && MathAbs(net-184.0)<1e-8,
         "Paid ledger charge counted once; new leg pays entry plus future exit only");
  }

bool OperationalMatches(const VGOperationalFacts &facts,const string expected_state,const string expected_reason)
  {
   string reason;
   const string state=VGOperationalState(facts,reason);
   return state==expected_state && reason==expected_reason;
  }

void OperationalStateScenarios()
  {
   VGOperationalFacts f; ZeroMemory(f);
   f.phase=VG_ACTIVE; f.storage_ok=true; f.memory_ok=true; f.config_matches=true;
   f.add_ready=true; f.risk_known=true;
   Check(OperationalMatches(f,"RECONCILING","DEAL_HISTORY"),"Unknown ledger shows reconciliation instead of active");
   f.ledger_ready=true;
   Check(OperationalMatches(f,"ACTIVE","ADDS_READY"),"Successful ledger reconciliation immediately clears waiting status");
   f.add_ready=false;
   Check(OperationalMatches(f,"PAUSE_ADDS","ADD_GATE"),"Paused additions remain distinct from reconciliation");
   f.recovery_only=true;
   Check(OperationalMatches(f,"RECOVERY_ONLY","FROZEN_PLAN"),"Frozen recovery-only state stays explicit");
   f.trailing=true;
   Check(OperationalMatches(f,"PROTECTION_ACTIVE","COMMITTED_STOP"),"Committed stop visible after ledger recovery");
   f.ledger_ready=false;
   Check(OperationalMatches(f,"RECONCILING","DEAL_HISTORY"),"Pending ledger takes priority over ordinary protected state");
   f.ledger_ready=true; f.risk_overrun=true;
   Check(OperationalMatches(f,"RISK_OVERRUN","BUDGET_EXCEEDED"),"Current risk overrun takes priority over protection");
   f.phase=VG_CLOSING;
   Check(OperationalMatches(f,"CLOSING","CLOSE_IN_PROGRESS"),"Closing takes priority over prior risk and wait status");
   f.memory_ok=false;
   Check(OperationalMatches(f,"RECOVERY_REQUIRED","MEMORY"),"Unresolved closure memory takes priority over closing");
   f.storage_ok=false;
   Check(OperationalMatches(f,"RECOVERY_REQUIRED","STORAGE"),"Storage failure is never hidden by prior protection");
   f.storage_ok=true; f.memory_ok=true; f.phase=VG_RECOVERY;
   Check(OperationalMatches(f,"RECOVERY_REQUIRED","RECOVERY_PHASE"),"Ownership or recovery phase cannot be reported active");
   f.phase=VG_ACTIVE; f.unprotected=true;
   Check(OperationalMatches(f,"RECOVERY_REQUIRED","BROKER_PROTECTION"),"Missing broker protection remains urgent even after reconciliation");
   f.unprotected=false; f.pending_entry=true; f.pending_overdue=true;
   Check(OperationalMatches(f,"RECOVERY_REQUIRED","ENTRY_EVIDENCE"),"Overdue entry evidence remains a recovery warning");
   f.pending_overdue=false; f.risk_overrun=false;
   Check(OperationalMatches(f,"RECONCILING","ENTRY_INTENT"),"Pending entry is distinguishable from ledger waiting");
   f.pending_entry=false; f.trailing=false; f.recovery_only=false; f.risk_known=false;
   Check(OperationalMatches(f,"PAUSE_ADDS","RISK_UNAVAILABLE"),"Missing risk valuation does not show additions ready");
   f.risk_known=true; f.config_matches=false;
   Check(OperationalMatches(f,"PAUSE_ADDS","CONFIG_MISMATCH"),"Changed input anchors keep the view paused");
   f.phase=VG_FLAT; f.ledger_ready=false;
   Check(OperationalMatches(f,"FLAT","NO_BASKET"),"Closed basket cannot retain an active reconciliation warning");
   const string old_wait="RECOVERY REQUIRED: waiting for deal history";
   Check(VGOperationalLabel("PROTECTION_ACTIVE","COMMITTED_STOP",old_wait,"READY")=="PROTECTION ACTIVE" &&
         VGOperationalLabel("ACTIVE","ADDS_READY",old_wait,"READY")=="ACTIVE",
         "Display ignores the historical wait once the current basket is ready");
   Check(VGOperationalLabel("CLOSING","CLOSE_IN_PROGRESS",old_wait,"READY")=="CLOSING" &&
         VGOperationalLabel("RECOVERY_REQUIRED","MEMORY",old_wait,"ATTRIBUTION_UNRESOLVED")=="RECOVERY REQUIRED: ATTRIBUTION_UNRESOLVED",
         "Display preserves current closing and memory failure rather than stale wait");
   Check(VGOperationalLabel("FLAT","NO_BASKET",old_wait,"READY")=="FLAT" &&
         VGOperationalLabel("FLAT","NO_BASKET","ENTRY BLOCKED: structural memory","READY")=="ENTRY BLOCKED: structural memory",
         "Display clears stale active warning when flat but retains actionable flat rejection");
  }

#include "DashboardLayoutScenarios.mqh"

void ContextualDecisionScenarios()
  {
   VGResearchUniverse u; ZeroMemory(u); u.complete=true; u.count=2;
   u.items[0].plan.selected_mask=1; u.items[1].plan.selected_mask=3;
   u.items[0].plan.depth=1; u.items[1].plan.depth=2;
   VGContextualEvidence e; ZeroMemory(e);
   VGContextualScore scores[2]; ZeroMemory(scores);
   scores[0].mask=1; scores[0].supported=true; scores[0].within_limits=true; scores[0].utility=0.1;
   scores[1].mask=3; scores[1].supported=true; scores[1].within_limits=true; scores[1].utility=0.2;
   VGContextualDecision d=VGContextualEvaluate(u,e,scores,100);
   Check(d.status=="NO_MODEL" && d.reason=="REPLAY_PARITY_UNVERIFIED" && d.mask==0,"Unverified replay cannot recommend an action");
   e.replay_verified=true; e.protocol_approved=true; e.costs_known=true; e.model="SYNTHETIC_TEST"; e.training_end_ms=99;
   d=VGContextualEvaluate(u,e,scores,100);
   Check(d.status=="CANDIDATE" && d.mask==3,"Positive conservative utility ranks supported feasible masks");
   scores[1].within_limits=false; d=VGContextualEvaluate(u,e,scores,100);
   Check(d.mask==1,"Tail/exposure limits override a larger supplied utility");
   scores[0].supported=false; d=VGContextualEvaluate(u,e,scores,100);
   Check(d.status=="ABSTAIN" && d.mask==0,"Unsupported geometry cannot be recommended");
   scores[0].supported=true; scores[0].utility=0; d=VGContextualEvaluate(u,e,scores,100);
   Check(d.status=="ABSTAIN","Zero utility cannot beat local abstention");
   scores[0].utility=0.2; scores[1].within_limits=true; d=VGContextualEvaluate(u,e,scores,100);
   Check(d.status=="ABSTAIN" && d.reason=="TIED_UTILITY","Exact positive tie abstains deterministically");
   e.training_end_ms=100; d=VGContextualEvaluate(u,e,scores,100);
   Check(d.status=="NO_MODEL" && d.reason=="MODEL_EVIDENCE_UNAVAILABLE","Training at or after decision is unavailable");
   e.training_end_ms=99; e.costs_known=false; d=VGContextualEvaluate(u,e,scores,100);
   Check(d.status=="NO_MODEL" && d.reason=="COST_UNQUALIFIED","Unknown costs block a modeled recommendation");
  }

// --- Cumulative suite entry ---
int VGRunFoundationTests()
  {
   ProfileResolutionScenarios();
   DashboardLayoutScenarios();
   ExtendedGeometryScenarios();
   OpportunityContextScenarios();
   StructuralMemoryScenarios();
   StructuralQuoteObservationScenarios();
   StructuralClosureTimestampScenarios();
   StructuralStoreScenarios();
   InterruptedLegacyStoreScenarios();
   StructuralClosureScenarios();
   CloseReceiptScenarios();
   CloseResponseReconciliationScenarios();
   OperationalStateScenarios();
   AdaptiveAdditionGateScenarios();
   ExtendedPlanningScenarios();
   ResearchCandidateScenarios();
   GeometryReplayScenarios();
   ContextualDecisionScenarios();
   PlannerOracleScenarios();
   ExtendedExitScenarios();
   ActivationTargetValuationScenarios();
   ActivationTargetReuseScenarios();
   CostEvidenceScenarios();
   AdaptiveCostScenarios();
   WeightedObservations();
   PivotVectors();
   CrossingScenarios();
   BasketPlanScenarios();
   AdaptiveMathScenarios();
   RegimeScenarios();
   PressureTrailingScenarios();
   RecoveryScenarios();
   DurableStateScenarios();
   ExitPolicyStateScenarios();
   MonetaryExitScenarios();
   HybridExitScenarios();
   ShadowExitScenarios();
   ExecutionScenarios();
   RiskPolicyScenarios();
   Check(VGRiskMultiple(-30.0,20.0)==-1.5 && VGRiskMultiple(10.0,20.0)==0.5,
         "Realized risk multiples are not clipped");
   Check(VGRiskMultiple(10.0,0.0)==EMPTY_VALUE && VGRiskMultiple(10.0,EMPTY_VALUE)==EMPTY_VALUE,
         "Missing or zero risk denominators remain unavailable");
   PlanningScenarios();
   Check(VGProtectionShortfall(50.0,42.0)==8.0,"Desired versus committed shortfall is distinct");
   Check(VGProtectionShortfall(50.0,60.0)==0.0 && VGProtectionShortfall(50.0,EMPTY_VALUE)==EMPTY_VALUE,
         "Shortfall cannot invent missing protection or become negative");
   ResearchScenarios();
   FrozenGeometryScenarios();
   GeometryFeasibilityScenarios();
   GeometrySelectionScenarios();
   PrintFormat("VWAP GRID NATIVE: %d/%d passed; failures=%d",
               g_checks-g_failures,g_checks,g_failures);
   return g_failures==0 ? INIT_SUCCEEDED : INIT_FAILED;
  }

#endif
