#ifndef VWAP_GRID_PLANNING_MQH
#define VWAP_GRID_PLANNING_MQH
#include "BasketMath.mqh"

#define VG_MAX_GEOMETRIES 64

double VGRiskMultiple(const double realized,const double denominator)
  {
   if(!VGValidNumber(realized) || !VGValidNumber(denominator) || denominator<=0.0) return EMPTY_VALUE;
   const double result=realized/denominator;
   return VGValidNumber(result) ? result : EMPTY_VALUE;
  }

enum VG_PLAN_STATUS { VG_PLAN_UNAVAILABLE=0, VG_PLAN_FEASIBLE=1, VG_PLAN_BUDGET=2,
                     VG_PLAN_CONSTRAINT=3, VG_PLAN_INVALID=4 };

struct VGPlanningContext
  {
   MqlTick tick;
   double base,minimum,maximum,step,cost,ledger,free_margin,account_volume,volume_limit,tick_size;
   int executed,live_count,fixed_max,recovery_offset;
   bool costs_known,ledger_known;
   bool adaptive17,cost_bootstrap;
   double entry_cost; // Only ADAPTIVE_17; legacy retains symmetric cost.
   double geometry_sigma; // Frozen unscaled planning observation; unused by legacy controls.
   VGExposure live[VG_MAX_MEMBERS];
  };

struct VGPlanResult
  {
   VG_PLAN_STATUS status;
   VGPlan plan;
   int expected,visited,valued,rbr_count;
   double next_volume,loss,margin,peak_lots,rbr;
   bool complete;
   int nrd_count;
   double nrd,coverage,nsc,ase;
   bool geometry_metrics_complete;
   string reason;
  };

// Native adapter: deterministic fixtures override only observable market
// valuations and broker constraints, not the evaluator or its decisions.
class CVGPlanningMarket
  {
public:
   string symbol;
   virtual bool Profit(const VG_DIRECTION dir,const double lots,const double entry,const double price,double &net)
     { return VGProjectedProfit(symbol,dir,lots,entry,price,net); }
   virtual bool Margin(const VG_DIRECTION dir,const double lots,const double entry,double &value)
     { return OrderCalcMargin(VGOrderType(dir),symbol,lots,entry,value) && VGValidNumber(value) && value>=0.0; }
   virtual bool Stop(const VG_DIRECTION dir,const MqlTick &tick,const double price)
     { return VGStopValid(symbol,dir,tick,price); }
   virtual bool Filling()
     { ENUM_ORDER_TYPE_FILLING filling; return VGFilling(symbol,filling); }
  };

struct VGScenario
  {
   int count;
   double lots,margin;
   double volumes[VG_MAX_PIVOTS],entries[VG_MAX_PIVOTS];
  };

double VGFutureLegCost(const VGPlanningContext &c)
  { return c.adaptive17 ? c.entry_cost+c.cost : 2.0*c.cost; }

bool VGPlanningNet(CVGPlanningMarket &market,const VGPlanningContext &c,const VG_DIRECTION dir,
                   const VGScenario &s,const double quote,double &net)
  {
   net=c.ledger;
   if(!c.ledger_known || !VGValidNumber(net) || !VGValidNumber(c.cost) || c.cost<0.0 ||
      (c.adaptive17 && (!VGValidNumber(c.entry_cost) || c.entry_cost<0.0 || !VGValidNumber(VGFutureLegCost(c)))) ||
      !VGValidNumber(quote) || c.live_count<0 || c.live_count>VG_MAX_MEMBERS ||
      s.count<0 || s.count>VG_MAX_PIVOTS) return false;
   for(int i=0;i<c.live_count;i++)
     {
      double p;
      if(!VGValidNumber(c.live[i].swap) || !VGValidNumber(c.live[i].volume) || c.live[i].volume<=0.0 ||
         !VGValidNumber(c.live[i].price) ||
         !market.Profit(dir,c.live[i].volume,c.live[i].price,quote,p) || !VGValidNumber(p)) return false;
      net+=p+c.live[i].swap-c.live[i].volume*c.cost;
     }
   for(int i=0;i<s.count;i++)
     {
      double p;
      if(!market.Profit(dir,s.volumes[i],s.entries[i],quote,p) || !VGValidNumber(p)) return false;
      net+=p-VGFutureLegCost(c)*s.volumes[i];
     }
   return VGValidNumber(net);
  }

bool VGPlanningFail(VGPlanResult &out,const VG_PLAN_STATUS status,const string reason)
  {
   out.status=status; out.reason=reason; out.complete=false;
   return false;
  }

bool VGPlanningNode(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPlan &plan,
                    const int level,const double entry,const double budget,const double current_net,
                    const bool diagnostic,VGScenario &s,VGPlanResult &out);

// RBR is observational only. Use a bounded favorable BE bracket and
// verify the neighboring tick; unavailable projection is explicitly NA.
double VGScenarioRecoveryDistance(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPlan &plan,
                     const VGScenario &s,const double q)
  {
   const int dir=(int)plan.direction;
   const double den=dir*(q-VGInvalidation(plan));
   double net;
   if(!VGValidNumber(den) || den<=0.0 || !VGPlanningNet(market,c,plan.direction,s,q,net)) return EMPTY_VALUE;
   if(net>=0.0) return 0.0;
   if(!VGValidNumber(c.tick_size) || c.tick_size<=0.0) return EMPTY_VALUE;
   double lo=MathFloor(dir*q/c.tick_size);
   double hi=MathMax(lo+1.0,MathCeil(dir*plan.ladder.prices[dir>0 ? plan.ladder.count-1 : 0]/c.tick_size));
   if(!VGValidNumber(lo) || !VGValidNumber(hi) || MathAbs(lo)>9e15 || MathAbs(hi)>9e15 || hi<=lo ||
      !VGPlanningNet(market,c,plan.direction,s,dir*hi*c.tick_size,net)) return EMPTY_VALUE;
   double span=hi-lo;
   for(int i=0;i<16 && net<0.0;i++)
     {
      hi+=span; span*=2.0;
      if(!VGValidNumber(hi) || MathAbs(hi)>9e15 ||
         !VGPlanningNet(market,c,plan.direction,s,dir*hi*c.tick_size,net)) return EMPTY_VALUE;
     }
   if(net<0.0) return EMPTY_VALUE;
   for(int i=0;i<64 && hi-lo>1.0;i++)
     {
      const double mid=MathFloor(lo+(hi-lo)*0.5);
      if(!VGPlanningNet(market,c,plan.direction,s,dir*mid*c.tick_size,net)) return EMPTY_VALUE;
      if(net>=0.0) hi=mid; else lo=mid;
     }
   double previous;
   if(hi-lo>1.0 || !VGPlanningNet(market,c,plan.direction,s,dir*hi*c.tick_size,net) || net<0.0 ||
      !VGPlanningNet(market,c,plan.direction,s,dir*(hi-1.0)*c.tick_size,previous) || previous>=0.0) return EMPTY_VALUE;
   return MathMax(0.0,hi*c.tick_size-dir*q);
  }

double VGScenarioRBR(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPlan &plan,
                     const VGScenario &s,const double q)
  {
   const double distance=VGScenarioRecoveryDistance(market,c,plan,s,q);
   const double den=(int)plan.direction*(q-VGInvalidation(plan));
   if(!VGValidNumber(distance) || !VGValidNumber(den) || den<=0.0) return EMPTY_VALUE;
   return distance/den;
  }

bool VGPlanningNode(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPlan &plan,
                    const int level,const double entry,const double budget,const double current_net,
                    const bool diagnostic,VGScenario &s,VGPlanResult &out)
  {
   out.visited++;
   const double invalid=VGInvalidation(plan);
   const double spread=c.tick.ask-c.tick.bid;
   MqlTick tick=c.tick;
   if(plan.direction==VG_BUY) { tick.ask=entry; tick.bid=entry-spread; }
   else { tick.bid=entry; tick.ask=entry+spread; }
   if(!VGValidQuote(tick.bid,tick.ask)) return VGPlanningFail(out,VG_PLAN_INVALID,"INVALID_QUOTE");
   if(!market.Stop(plan.direction,tick,invalid)) return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"BROKER_STOP_DISTANCE");
   double volume=c.base;
   if(level>1)
     {
      const int recovery=VGRecoveryIndex(plan,level,c.recovery_offset);
      if(recovery<0) return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"RECOVERY_REFERENCE_MISSING");
      const double target=plan.ladder.prices[recovery];
      double existing,gross;
      if(!VGPlanningNet(market,c,plan.direction,s,target,existing) ||
         !market.Profit(plan.direction,c.base,entry,target,gross) || !VGValidNumber(gross))
         return VGPlanningFail(out,VG_PLAN_INVALID,"RECOVERY_PROJECTION_FAILED");
      const double gain=gross/c.base-VGFutureLegCost(c);
      if(!VGRecoveryVolume(existing,gain,c.base,c.minimum,c.maximum,c.step,volume))
         return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"RECOVERY_VOLUME_INVALID");
      if(!market.Profit(plan.direction,volume,entry,target,gross) || !VGValidNumber(gross))
         return VGPlanningFail(out,VG_PLAN_INVALID,"RECOVERY_PROJECTION_FAILED");
      if(existing+gross-VGFutureLegCost(c)*volume<-1e-8)
         return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"ROUNDED_TARGET_NOT_RECOVERED");
     }
   if(s.count==0) out.next_volume=volume;
   s.volumes[s.count]=volume; s.entries[s.count]=entry; s.count++;
   s.lots+=volume;
   if(!VGValidNumber(s.lots) || (c.volume_limit>0.0 && c.account_volume+s.lots>c.volume_limit+1e-9))
      return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"DIRECTIONAL_VOLUME_LIMIT");
   double margin;
   if(!market.Margin(plan.direction,volume,entry,margin) || !VGValidNumber(margin) || margin<0.0)
      return VGPlanningFail(out,VG_PLAN_INVALID,"MARGIN_CALC_FAILED");
   s.margin+=margin;
   double net;
   if(!VGPlanningNet(market,c,plan.direction,s,invalid,net))
      return VGPlanningFail(out,VG_PLAN_INVALID,"INVALIDATION_PROJECTION_FAILED");
   const double loss=MathMax(0.0,-net);
   out.valued++;
   out.loss=MathMax(out.loss,loss); out.margin=MathMax(out.margin,s.margin);
   double actual=0.0;
   for(int i=0;i<c.live_count;i++) actual+=c.live[i].volume;
   out.peak_lots=MathMax(out.peak_lots,actual+s.lots);
   if(budget>0.0 && loss>budget) return VGPlanningFail(out,VG_PLAN_BUDGET,"MONETARY_CAP");
   if(!VGValidNumber(s.margin) || s.margin+MathMax(0.0,current_net-net)>c.free_margin)
      return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"PROJECTED_EQUITY_MARGIN");
   if(c.adaptive17 || c.executed+s.count<=c.fixed_max)
     {
      bool profitable=false;
      const int dir=(int)plan.direction;
      for(int i=VGLevelIndex(plan,level)+dir;i>=0 && i<plan.ladder.count;i+=dir)
        {
         if(!VGPlanningNet(market,c,plan.direction,s,plan.ladder.prices[i],net))
            return VGPlanningFail(out,VG_PLAN_INVALID,"FIXED_TARGET_PROJECTION_FAILED");
         if(net>0.0) { profitable=true; break; }
        }
      if(!profitable) return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"NO_PROFITABLE_FIXED_TP");
     }
   if(diagnostic)
     {
      const double q=(plan.direction==VG_BUY ? tick.bid : tick.ask);
      const double distance=VGScenarioRecoveryDistance(market,c,plan,s,q);
      const double den=(int)plan.direction*(q-invalid);
      if(VGValidNumber(distance) && VGValidNumber(den) && den>0.0)
        {
         const double r=distance/den;
         if(VGValidNumber(r)) { out.rbr_count++; out.rbr=MathMax(out.rbr,r); }
         if(VGValidNumber(c.geometry_sigma) && c.geometry_sigma>0.0)
           {
            const double n=distance/c.geometry_sigma;
            if(VGValidNumber(n)) { out.nrd_count++; out.nrd=MathMax(out.nrd,n); }
           }
        }
     }
   // Each prefix is a possible stopping exposure. Extend it only with
   // higher indices; skipped levels never enter the scenario ledger.
   for(int next=level+1;next<=plan.depth;next++)
     {
      if(!VGLevelSelected(plan,next)) continue;
      VGScenario child=s;
      if(!VGPlanningNode(market,c,plan,next,plan.ladder.prices[VGLevelIndex(plan,next)],
                         budget,current_net,diagnostic,child,out)) return false;
     }
   return true;
  }

bool VGEvaluatePlan(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPlan &plan,
                    const int first_level,const double budget,const bool diagnostic,VGPlanResult &out)
  {
   ZeroMemory(out); out.plan=plan; out.rbr=0.0; out.coverage=EMPTY_VALUE; out.nsc=EMPTY_VALUE; out.ase=EMPTY_VALUE;
   if(!VGValidGeometry(plan) || (!c.adaptive17 && plan.depth>7) ||
      (c.adaptive17 && (VGPlannedCount(plan)>8 || !c.costs_known || budget<=0.0 ||
         (c.cost_bootstrap && (first_level!=1 || VGPlanMask(plan)!=1 || MathAbs(c.base-c.minimum)>1e-9)))) || !VGLevelSelected(plan,first_level) ||
      plan.ladder.count<2 || plan.ladder.count>VG_MAX_PIVOTS ||
      (plan.direction!=VG_BUY && plan.direction!=VG_SELL) ||
      plan.invalidation_index<0 || plan.invalidation_index>=plan.ladder.count ||
      VGLevelIndex(plan,first_level)<0 || VGLevelIndex(plan,first_level)>=plan.ladder.count ||
      VGLevelIndex(plan,plan.depth)<0 || VGLevelIndex(plan,plan.depth)>=plan.ladder.count ||
      (int)plan.direction*(VGLevelIndex(plan,plan.depth)-plan.invalidation_index)<=0)
      return VGPlanningFail(out,VG_PLAN_INVALID,"INVALID_PLAN");
   int remaining=0;
   for(int i=first_level+1;i<=plan.depth;i++) if(VGLevelSelected(plan,i)) remaining++;
   out.expected=1<<remaining;
   for(int i=0;i<plan.ladder.count;i++)
      if(!VGValidNumber(plan.ladder.prices[i]) || (i>0 && plan.ladder.prices[i]<=plan.ladder.prices[i-1]))
         return VGPlanningFail(out,VG_PLAN_INVALID,"INVALID_LADDER");
   double rounded;
   if(!VGValidNumber(budget) || budget<0.0 || !VGValidQuote(c.tick.bid,c.tick.ask) ||
      !VGValidNumber(c.free_margin) || c.free_margin<0.0 ||
      !VGValidNumber(c.account_volume) || c.account_volume<0.0 ||
      !VGValidNumber(c.volume_limit) || c.volume_limit<0.0 ||
      !VGRoundVolumeUp(c.base,c.minimum,c.maximum,c.step,rounded) ||
      c.base<=0.0 || MathAbs(rounded-c.base)>1e-9 || !c.ledger_known ||
      c.executed<0 || c.executed>=first_level || (first_level==1 && (c.live_count!=0 || c.executed!=0)) ||
      (first_level>1 && (c.live_count<1 || c.executed<1)))
      return VGPlanningFail(out,VG_PLAN_INVALID,"INVALID_CONTEXT");
   if(!market.Filling()) return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"FILLING_UNAVAILABLE");
   const double quote=(plan.direction==VG_BUY ? c.tick.bid : c.tick.ask);
   if(VGBoundaryReached(plan,quote)) return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"INVALIDATION_REACHED");
   VGScenario root; ZeroMemory(root);
   double current;
   if(!VGPlanningNet(market,c,plan.direction,root,quote,current))
      return VGPlanningFail(out,VG_PLAN_INVALID,"CURRENT_NET_UNAVAILABLE");
   if(first_level>1)
     {
      double existing;
      if(!VGPlanningNet(market,c,plan.direction,root,VGInvalidation(plan),existing))
         return VGPlanningFail(out,VG_PLAN_INVALID,"EXPOSURE_RISK_UNAVAILABLE");
      if(budget>0.0 && existing< -budget)
         return VGPlanningFail(out,VG_PLAN_BUDGET,"EXPOSURE_RISK_OVERRUN");
     }
   const double entry=(plan.direction==VG_BUY ? c.tick.ask : c.tick.bid);
   if(!VGPlanningNode(market,c,plan,first_level,entry,budget,current,diagnostic,root,out)) return false;
   out.complete=(out.visited==out.expected);
   out.status=VG_PLAN_FEASIBLE; out.reason="FEASIBLE";
   if(diagnostic && plan.selected_mask!=0 && first_level==1)
     {
      out.coverage=MathAbs(plan.ladder.prices[VGLevelIndex(plan,plan.depth)]-
                           plan.ladder.prices[plan.start]);
      if(VGValidNumber(c.geometry_sigma) && c.geometry_sigma>0.0 && VGValidNumber(out.coverage))
        {
         out.nsc=out.coverage/c.geometry_sigma;
         int previous=1;
         double ase=0.0;
         bool spacing_valid=true;
         for(int i=2;i<=plan.depth;i++)
           {
            if(!VGLevelSelected(plan,i)) continue;
            const double d=MathAbs(plan.ladder.prices[VGLevelIndex(plan,i)]-
                                   plan.ladder.prices[VGLevelIndex(plan,previous)])/c.geometry_sigma;
            if(!VGValidNumber(d) || d<=0.0) { spacing_valid=false; break; }
            const double e=MathAbs(MathLog(d));
            if(!VGValidNumber(e)) { spacing_valid=false; break; }
            ase=MathMax(ase,e); previous=i;
           }
         if(spacing_valid && VGPlannedCount(plan)>1) out.ase=ase;
         out.geometry_metrics_complete=out.complete && out.rbr_count==out.expected &&
            out.nrd_count==out.expected && VGValidNumber(out.rbr) && VGValidNumber(out.nrd) &&
            VGValidNumber(out.nsc) && VGValidNumber(out.loss) && VGValidNumber(out.peak_lots);
        }
     }
   return out.complete;
  }

int VGCounterfactualDepth(const VGPlanResult &results[],const double budget)
  {
   if(!VGValidNumber(budget) || budget<=0.0) return -1;
   int depth=0;
   for(int i=0;i<ArraySize(results);i++)
      if(results[i].status==VG_PLAN_FEASIBLE && results[i].complete &&
         VGValidNumber(results[i].loss) && results[i].loss<=budget)
         depth=(int)MathMax(depth,results[i].plan.depth);
   return depth;
  }

bool VGSelectRiskPlan(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPivotLadder &ladder,
                      const VGEntrySignal &signal,const VGConfig &config,const double budget,
                      const bool diagnostic,VGPlanResult &results[],VGPlanResult &selected,int &structural_max)
  {
   ZeroMemory(selected); structural_max=0;
   if(ArraySize(results)<VG_MAX_PIVOTS) return false;
   for(int i=0;i<ArraySize(results);i++) ZeroMemory(results[i]);
   bool found=false;
   const int ceiling=(int)MathMin(7,config.max_levels);
   for(int depth=1;depth<=ceiling;depth++)
     {
      VGConfig limited=config; limited.max_levels=depth;
      VGPlan p;
      if(!VGBuildPlan(ladder,signal,limited,p) || p.depth!=depth) continue;
      structural_max=depth;
      if(VGEvaluatePlan(market,c,p,1,budget,diagnostic,results[depth-1]))
        { selected=results[depth-1]; found=true; }
     }
   return found;
  }

// Enumerate every admissible mask containing L1. No unobserved market paths
// are simulated here; each candidate has a complete deterministic envelope.
int VGEvaluateGeometries(CVGPlanningMarket &market,const VGPlanningContext &c,
                        const VGPivotLadder &ladder,const VGEntrySignal &signal,
                        const VGConfig &config,const double budget,
                        VGPlanResult &results[],int &structural_max)
  {
   structural_max=0;
   if(ArraySize(results)<VG_MAX_GEOMETRIES) return 0;
   for(int i=0;i<ArraySize(results);i++) ZeroMemory(results[i]);
   int count=0;
   if(ladder.count<2 || ladder.count>VG_LEGACY_MAX_PIVOTS || signal.pivot_index<0 ||
      signal.pivot_index>=ladder.count || config.invalidation_offset<1 ||
      (signal.direction!=VG_BUY && signal.direction!=VG_SELL)) return 0;
   const int adverse=(signal.direction==VG_BUY ? signal.pivot_index : ladder.count-1-signal.pivot_index);
   const int favorable=ladder.count-1-adverse;
   const int depth=adverse-config.invalidation_offset+1;
   if(depth<1 || depth>7 || favorable<1) return 0;
   for(int mask=1;mask<(1<<depth);mask+=2)
     {
      VGPlan plan;
      if(!VGBuildGeometry(ladder,signal,config,mask,plan)) continue;
      structural_max=(int)MathMax(structural_max,plan.depth);
      if(count>=ArraySize(results)) return 0; // Unreachable under real-ladder bound.
      VGEvaluatePlan(market,c,plan,1,budget,true,results[count]);
      count++;
     }
   return count;
  }

bool VGGeometryFinanciallyFeasible(const VGPlanResult &r)
  {
   return r.status==VG_PLAN_FEASIBLE && r.complete && VGValidGeometry(r.plan);
  }

bool VGGeometryComparable(const VGPlanResult &r,const bool spacing)
  {
   return VGGeometryFinanciallyFeasible(r) && r.geometry_metrics_complete &&
          VGValidNumber(r.rbr) && VGValidNumber(r.nrd) && VGValidNumber(r.loss) &&
          VGValidNumber(r.peak_lots) && VGValidNumber(r.coverage) &&
          (!spacing || (VGPlannedCount(r.plan)>1 && VGValidNumber(r.ase)));
  }

bool VGGeometryDominates(const VGPlanResult &a,const VGPlanResult &b,const bool spacing)
  {
   const int ac=VGPlannedCount(a.plan),bc=VGPlannedCount(b.plan);
   if(a.loss>b.loss || a.rbr>b.rbr || a.nrd>b.nrd || a.peak_lots>b.peak_lots ||
      a.coverage<b.coverage || ac<bc || (spacing && a.ase>b.ase)) return false;
   return a.loss<b.loss || a.rbr<b.rbr || a.nrd<b.nrd || a.peak_lots<b.peak_lots ||
          a.coverage>b.coverage || ac>bc || (spacing && a.ase<b.ase);
  }

// Final canonical tie: compare selected original structural indices, not masks.
bool VGGeometryIndexBefore(const VGPlan &a,const VGPlan &b)
  {
   int ia=1,ib=1;
   while(true)
     {
      while(ia<=a.depth && !VGLevelSelected(a,ia)) ia++;
      while(ib<=b.depth && !VGLevelSelected(b,ib)) ib++;
      if(ia>a.depth || ib>b.depth) return ia>a.depth && ib<=b.depth;
      if(ia!=ib) return ia<ib;
      ia++; ib++;
     }
  }

bool VGGeometryBetter(const VGPlanResult &a,const VGPlanResult &b,const VG_GEOMETRY_RULE rule)
  {
   if(rule==SPACING_FIRST && a.ase!=b.ase) return a.ase<b.ase;
   if(rule==COVERAGE_FIRST && a.coverage!=b.coverage) return a.coverage>b.coverage;
   if(a.nrd!=b.nrd) return a.nrd<b.nrd;
   if(rule==RECOVERY_FIRST && a.rbr!=b.rbr) return a.rbr<b.rbr;
   if(a.loss!=b.loss) return a.loss<b.loss;
   if(rule!=RECOVERY_FIRST && a.rbr!=b.rbr) return a.rbr<b.rbr;
   if(a.peak_lots!=b.peak_lots) return a.peak_lots<b.peak_lots;
   if(a.coverage!=b.coverage) return a.coverage>b.coverage;
   const int ac=VGPlannedCount(a.plan),bc=VGPlannedCount(b.plan);
   if(ac!=bc) return ac>bc;
   return VGGeometryIndexBefore(a.plan,b.plan);
  }

// pool=0 all, 1 singleton, 2 multi-entry. The spacing frontier is only defined for pool 2.
bool VGGeometryInPool(const VGPlanResult &r,const int pool,const bool spacing)
  {
   const int n=VGPlannedCount(r.plan);
   return VGGeometryComparable(r,spacing) && (pool==0 || (pool==1 ? n==1 : n>1));
  }

bool VGGeometryOnFrontier(const VGPlanResult &all[],const int count,const int index,
                          const int pool,const bool spacing)
  {
   if(count<0 || count>ArraySize(all) || index<0 || index>=count ||
      !VGGeometryInPool(all[index],pool,spacing)) return false;
   for(int i=0;i<count;i++)
      if(i!=index && VGGeometryInPool(all[i],pool,spacing) &&
         VGGeometryDominates(all[i],all[index],spacing)) return false;
   return true;
  }

int VGGeometryPoolWinner(const VGPlanResult &all[],const int count,const int pool,
                         const VG_GEOMETRY_RULE rule)
  {
   int best=-1;
   const bool spacing=(rule==SPACING_FIRST);
   for(int i=0;i<count;i++)
      if(VGGeometryOnFrontier(all,count,i,pool,spacing) &&
         (best<0 || VGGeometryBetter(all[i],all[best],rule))) best=i;
   return best;
  }

int VGSelectGeometry(const VGPlanResult &all[],const int count,const VG_GEOMETRY_RULE rule,
                      const bool prefer_multi,bool &fallback)
  {
   fallback=false;
   if(count<0 || count>ArraySize(all) || rule<RECOVERY_FIRST || rule>COVERAGE_FIRST) return -1;
   bool feasible=false,multi_feasible=false;
   for(int i=0;i<count;i++)
      if(VGGeometryFinanciallyFeasible(all[i]))
        {
         feasible=true;
         if(VGPlannedCount(all[i].plan)>1) multi_feasible=true;
        }
   if(!feasible) return -1;
   int chosen=-1;
   if(prefer_multi)
     {
      if(multi_feasible) chosen=VGGeometryPoolWinner(all,count,2,rule);
      else chosen=VGGeometryPoolWinner(all,count,1,rule==SPACING_FIRST ? RECOVERY_FIRST : rule);
     }
   else if(rule==SPACING_FIRST)
     {
      const int single=VGGeometryPoolWinner(all,count,1,RECOVERY_FIRST);
      const int multi=VGGeometryPoolWinner(all,count,2,SPACING_FIRST);
      if(single<0) chosen=multi;
      else if(multi<0) chosen=single;
      else chosen=VGGeometryBetter(all[multi],all[single],RECOVERY_FIRST) ? multi : single;
     }
   else chosen=VGGeometryPoolWinner(all,count,0,rule);
   fallback=(chosen<0);
   return chosen;
  }

#endif
