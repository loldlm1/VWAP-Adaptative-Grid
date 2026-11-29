#ifndef VWAP_GRID_PLANNING_MQH
#define VWAP_GRID_PLANNING_MQH
#include "BasketMath.mqh"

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
   VGExposure live[VG_MAX_MEMBERS];
  };

struct VGPlanResult
  {
   VG_PLAN_STATUS status;
   VGPlan plan;
   int expected,visited,valued,rbr_count;
   double next_volume,loss,margin,peak_lots,rbr;
   bool complete;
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

bool VGPlanningNet(CVGPlanningMarket &market,const VGPlanningContext &c,const VG_DIRECTION dir,
                   const VGScenario &s,const double quote,double &net)
  {
   net=c.ledger;
   if(!c.ledger_known || !VGValidNumber(net) || !VGValidNumber(c.cost) || c.cost<0.0 ||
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
      net+=p-2.0*c.cost*s.volumes[i];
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
double VGScenarioRBR(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPlan &plan,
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
   return MathMax(0.0,(hi*c.tick_size-dir*q)/den);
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
      const double gain=gross/c.base-2.0*c.cost;
      if(!VGRecoveryVolume(existing,gain,c.base,c.minimum,c.maximum,c.step,volume))
         return VGPlanningFail(out,VG_PLAN_CONSTRAINT,"RECOVERY_VOLUME_INVALID");
      if(!market.Profit(plan.direction,volume,entry,target,gross) || !VGValidNumber(gross))
         return VGPlanningFail(out,VG_PLAN_INVALID,"RECOVERY_PROJECTION_FAILED");
      if(existing+gross-2.0*c.cost*volume<-1e-8)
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
   if(c.executed+s.count<=c.fixed_max)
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
      const double r=VGScenarioRBR(market,c,plan,s,q);
      if(VGValidNumber(r)) { out.rbr_count++; out.rbr=MathMax(out.rbr,r); }
     }
   // Each prefix is a possible stopping exposure. Extend it only with
   // higher indices; skipped levels never enter the scenario ledger.
   for(int next=level+1;next<=plan.depth;next++)
     {
      VGScenario child=s;
      if(!VGPlanningNode(market,c,plan,next,plan.ladder.prices[VGLevelIndex(plan,next)],
                         budget,current_net,diagnostic,child,out)) return false;
     }
   return true;
  }

bool VGEvaluatePlan(CVGPlanningMarket &market,const VGPlanningContext &c,const VGPlan &plan,
                    const int first_level,const double budget,const bool diagnostic,VGPlanResult &out)
  {
   ZeroMemory(out); out.plan=plan; out.rbr=0.0;
   if(plan.depth<1 || plan.depth>7 || first_level<1 || first_level>plan.depth ||
      plan.ladder.count<2 || plan.ladder.count>VG_MAX_PIVOTS ||
      (plan.direction!=VG_BUY && plan.direction!=VG_SELL) ||
      plan.invalidation_index<0 || plan.invalidation_index>=plan.ladder.count ||
      VGLevelIndex(plan,first_level)<0 || VGLevelIndex(plan,first_level)>=plan.ladder.count ||
      VGLevelIndex(plan,plan.depth)<0 || VGLevelIndex(plan,plan.depth)>=plan.ladder.count ||
      (int)plan.direction*(VGLevelIndex(plan,plan.depth)-plan.invalidation_index)<=0)
      return VGPlanningFail(out,VG_PLAN_INVALID,"INVALID_PLAN");
   out.expected=1<<(plan.depth-first_level);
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

#endif
