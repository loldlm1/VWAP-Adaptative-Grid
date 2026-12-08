#ifndef VWAP_GRID_GEOMETRY_REPLAY_MQH
#define VWAP_GRID_GEOMETRY_REPLAY_MQH
#include "ExtendedPlanning.mqh"
#include "ExitPolicy.mqh"

// Conditional, opportunity-local quotation replay. Not a broker fill or a
// sequential policy simulator. Every result remains unqualified until parity.
#define VG_GEOMETRY_REPLAY_LIMIT 32
enum VG_GEOMETRY_STATUS { VG_GEOMETRY_OPEN=0, VG_GEOMETRY_EXIT=1, VG_GEOMETRY_CENSORED=2 };
struct VGGeometryReplay
  {
   long opportunity,start,last,horizon,recovery_ms;
   VGPlan plan;
   VGPlanningContext context;
   VGExitState protection;
   VG_GEOMETRY_STATUS status;
   string reason;
   int deepest,filled_mask,missed_mask,retired_mask;
   bool baseline,observed;
   double previous,initial_margin,external_volume,used_margin,budget,limit,lock_percent;
   double mark,peak,trough,exit_quote;
  };
void VGGeometryCensor(VGGeometryReplay &r,const string reason)
  { r.status=VG_GEOMETRY_CENSORED; r.reason=reason; }

bool VGGeometryBegin(VGGeometryReplay &r,const long opportunity,const VGPlanningContext &context,
                     const VGPlanResult &candidate,const double budget,const double ceiling,
                     const double lock_percent,const long horizon,const VG_COST_QUALITY quality)
  {
   ZeroMemory(r); r.opportunity=opportunity; r.start=context.tick.time_msc; r.last=r.start; r.horizon=horizon;
   r.plan=candidate.plan; r.context=context; r.budget=budget; r.limit=MathMin(budget,ceiling);
   r.lock_percent=lock_percent; r.mark=EMPTY_VALUE; r.peak=EMPTY_VALUE; r.trough=EMPTY_VALUE; r.exit_quote=EMPTY_VALUE;
   r.protection.reached=-1; r.initial_margin=context.free_margin; r.external_volume=context.account_volume;
   if(quality!=VG_COST_KNOWN || !context.costs_known || context.cost_bootstrap)
     { VGGeometryCensor(r,"COST_UNQUALIFIED"); return false; }
   if(opportunity<=0 || r.start<=0 || horizon<=0 || !context.ledger_known || context.live_count!=0 ||
      context.executed!=0 || context.ledger!=0.0 || !VGValidGeometry(r.plan) ||
      candidate.status!=VG_PLAN_FEASIBLE || !candidate.complete || !VGValidNumber(budget) || budget<=0 || !VGValidNumber(ceiling) || ceiling<=0 ||
      !VGValidNumber(r.limit) || r.limit<=0.0 || !VGValidNumber(context.entry_cost) || context.entry_cost<0 ||
      !VGValidNumber(context.cost) || context.cost<0 || !VGValidNumber(context.free_margin) || context.free_margin<0 ||
      !VGValidNumber(context.account_volume) || context.account_volume<0 ||
      !VGValidNumber(candidate.loss) || candidate.loss>r.limit || !VGValidNumber(candidate.next_volume) ||
      candidate.next_volume<=0.0 || !VGValidQuote(context.tick.bid,context.tick.ask) ||
      context.tick.bid<=0 || context.tick.ask<=0 || !VGValidNumber(lock_percent) || lock_percent<=0 || lock_percent>=100)
     { VGGeometryCensor(r,"INITIAL_CONTEXT"); return false; }
   r.context.live_count=1; r.context.executed=1; r.deepest=1; r.filled_mask=1;
   ZeroMemory(r.context.live[0]);
   r.context.live[0].price=(r.plan.direction==VG_BUY ? context.tick.ask : context.tick.bid);
   r.context.live[0].volume=candidate.next_volume;
   r.context.ledger=-candidate.next_volume*context.entry_cost;
   // Initial leg margin is evaluated on the next observed tick, not in the
   // incumbent's order-send path. Candidate.margin is the entire plan peak.
   return true;
  }
void VGGeometryProjection(VGGeometryReplay &r,CVGExitProjection &p)
  {
   p.direction=r.plan.direction; p.ledger=r.context.ledger; p.cost=r.context.cost; p.count=r.context.live_count;
   for(int i=0;i<p.count;i++) p.legs[i]=r.context.live[i];
  }
void VGGeometryExit(VGGeometryReplay &r,const string reason,const double quote)
  { r.status=VG_GEOMETRY_EXIT; r.reason=reason; r.exit_quote=quote; }

void VGGeometryStep(CVGPlanningMarket &market,CVGExitProjection &projection,VGGeometryReplay &r,
                    const MqlTick &tick,const VGExitMarket &constraints,const bool add_allowed)
  {
   if(r.status!=VG_GEOMETRY_OPEN) return;
   if(tick.time_msc<r.last || !VGValidQuote(tick.bid,tick.ask) || tick.bid<=0 || tick.ask<=0)
     { VGGeometryCensor(r,"QUOTE_OR_ORDER"); return; }
   if(tick.time_msc==r.last && tick.bid==r.context.tick.bid && tick.ask==r.context.tick.ask) return;
   if(tick.time_msc>r.start+r.horizon) { VGGeometryCensor(r,"HORIZON"); return; }
   // Swap and intervening broker/account conditions are not observable for
   // an unexecuted basket. Never carry a zero-swap assumption over rollover.
   if(tick.time_msc/86400000!=r.start/86400000) { VGGeometryCensor(r,"ROLLOVER"); return; }
   const bool had_observation=r.observed;
   const double previous=(r.plan.direction==VG_BUY ? r.context.tick.ask : r.context.tick.bid);
   r.last=tick.time_msc; r.context.tick=tick;
   const double quote=(r.plan.direction==VG_BUY ? tick.bid : tick.ask);
   const double entry=(r.plan.direction==VG_BUY ? tick.ask : tick.bid);
   VGGeometryProjection(r,projection);
   if(!projection.Net(quote,r.mark)) { VGGeometryCensor(r,"NET_UNAVAILABLE"); return; }
   r.peak=(r.observed ? MathMax(r.peak,r.mark) : r.mark);
   r.trough=(r.observed ? MathMin(r.trough,r.mark) : r.mark); r.observed=true;
   if(VGBoundaryReached(r.plan,quote)) { VGGeometryExit(r,"INVALIDATION",quote); return; }
   if(r.mark<=-r.budget) { VGGeometryExit(r,"MONETARY",quote); return; }
   if(r.protection.active && (double)r.plan.direction*(quote-r.protection.stop)<=0)
     { VGGeometryExit(r,"PROTECTION",quote); return; }
   VGExitMarket m=constraints; m.quote=quote; m.time_ms=tick.time_msc;
   if(m.tick_size!=r.context.tick_size || !VGValidNumber(m.stops) || !VGValidNumber(m.freeze) || m.stops<0 || m.freeze<0)
     { VGGeometryCensor(r,"BROKER_CONSTRAINTS"); return; }
   double target;
   const VG_TARGET_STATUS target_status=VGExitTarget17(projection,r.plan,r.deepest,target);
   if(target_status==VG_TARGET_UNAVAILABLE) { VGGeometryCensor(r,"TARGET_UNAVAILABLE"); return; }
   VGExitDecision d;
   VGAdaptiveExit17AtTarget(projection,r.plan,r.deepest,VG_COST_KNOWN,r.lock_percent,m,r.protection,target_status,target,d);
   if(d.attempt && r.recovery_ms==0) r.recovery_ms=tick.time_msc;
   if(d.fallback) { VGGeometryExit(r,"FALLBACK",quote); return; }
   if(d.advanced && !market.Stop(r.plan.direction,tick,d.next.stop))
     { VGGeometryCensor(r,"STOP_RECHECK_UNSUPPORTED"); return; }
   r.protection=d.next;
   if(tick.time_msc==r.start+r.horizon) { VGGeometryCensor(r,"HORIZON"); return; }
   if(r.protection.active || r.deepest>=r.plan.depth) return;
   int crossed=0,level=0;
   for(int i=r.deepest+1;i<=r.plan.depth;i++)
     if(had_observation && VGLevelSelected(r.plan,i) && VGAdverseCross(r.plan.direction,previous,entry,r.plan.ladder.prices[VGLevelIndex(r.plan,i)]))
       crossed|=1<<(i-1);
   if(!add_allowed || !r.baseline)
     { r.missed_mask|=crossed; r.baseline=add_allowed; r.previous=entry; return; }
   for(int i=r.deepest+1;i<=r.plan.depth;i++)
     if(VGLevelSelected(r.plan,i) && VGAdverseCross(r.plan.direction,r.previous,entry,r.plan.ladder.prices[VGLevelIndex(r.plan,i)])) level=i;
   r.previous=entry;
   if(level==0) return;
   const int bit=1<<(level-1);
   r.missed_mask|=crossed&~bit;
   // Opportunity-local margin: freeze external volume and opening free
   // margin, account for the hypothetical legs, and use conservative net.
   // This cannot reconstruct a different sequential account's capacity.
   double lots=0,margin=0;
   for(int i=0;i<r.context.live_count;i++)
     {
      double leg_margin;
      if(!market.Margin(r.plan.direction,r.context.live[i].volume,r.context.live[i].price,leg_margin) ||
         !VGValidNumber(leg_margin) || leg_margin<0)
        { VGGeometryCensor(r,"MARGIN_UNAVAILABLE"); return; }
      margin+=leg_margin; lots+=r.context.live[i].volume;
     }
   r.used_margin=margin;
   r.context.free_margin=r.initial_margin+r.mark-margin;
   r.context.account_volume=r.external_volume+lots;
   if(r.context.free_margin<0) { VGGeometryCensor(r,"MARGIN_PATH_UNSUPPORTED"); return; }
   VGPlanResult candidate;
   if(!VGEvaluatePlan(market,r.context,r.plan,level,r.limit,false,candidate))
     {
      if(candidate.status==VG_PLAN_BUDGET || candidate.status==VG_PLAN_CONSTRAINT) { r.missed_mask|=bit; return; }
      VGGeometryCensor(r,"PLAN_REVALIDATION_UNAVAILABLE"); return;
     }
   if(r.context.live_count>=8 || !VGValidNumber(candidate.next_volume) || candidate.next_volume<=0)
     { VGGeometryCensor(r,"VOLUME_UNSUPPORTED"); return; }
   const int slot=r.context.live_count++;
   ZeroMemory(r.context.live[slot]); r.context.live[slot].price=entry; r.context.live[slot].volume=candidate.next_volume;
   r.context.ledger-=candidate.next_volume*r.context.entry_cost;
   r.context.executed++; r.deepest=level; r.filled_mask|=bit;
   r.retired_mask|=VGPlanMask(r.plan)&(bit-1)&~r.filled_mask;
   r.missed_mask|=r.retired_mask;
  }
#endif
