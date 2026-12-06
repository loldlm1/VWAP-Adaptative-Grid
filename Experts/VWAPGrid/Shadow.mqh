#ifndef VWAP_GRID_SHADOW_MQH
#define VWAP_GRID_SHADOW_MQH
#include "ExitPolicy.mqh"

#define VG_SHADOW_POLICIES 4
#define VG_SHADOW_LIMIT 256

enum VG_SHADOW_STATUS { VG_SHADOW_OPEN=0, VG_SHADOW_EXIT=1, VG_SHADOW_CENSORED=2 };
enum VG_SHADOW_REASON { VG_SHADOW_NONE=0, VG_SHADOW_INVALIDATION=1, VG_SHADOW_STOP=2,
   VG_SHADOW_TP=3, VG_SHADOW_FALLBACK=4, VG_SHADOW_CAP=5, VG_SHADOW_PROJECTION=6,
   VG_SHADOW_HORIZON=7, VG_SHADOW_END=8, VG_SHADOW_CAPACITY=9, VG_SHADOW_UNSUPPORTED=10 };

struct VGShadowPolicy
  {
   VGExitState protection;
   VG_SHADOW_STATUS status;
   VG_SHADOW_REASON reason;
   bool observed,rollover;
   long last;
   double quote,net,peak,shortfall,max_shortfall;
  };

struct VGShadowCohort
  {
   long id,start,horizon;
   VGPlan plan;
   VG_PLANNING_POLICY planning_policy;
   int deepest,executed,fixed_max,trailing_offset,count;
   double ledger,cost,loss_cap;
   bool costs_known;
   VGExposure legs[VG_MAX_MEMBERS];
   VGShadowPolicy policies[VG_SHADOW_POLICIES];
  };

double VGShadowPercent(const int index)
  {
   return index==0 ? 0.0 : 25.0*(double)index;
  }

long VGShadowHorizon(const ENUM_TIMEFRAMES pivot)
  {
   const int seconds=PeriodSeconds(pivot);
   if(seconds<=0) return 0;
   return (long)MathMin(86400.0,2.0*(double)seconds)*1000;
  }

bool VGShadowRollover(const long start,const long now)
  {
   // Broker-calendar date boundary is an observable proxy, not a swap schedule.
   return now/86400000!=start/86400000;
  }

void VGShadowInit(VGShadowPolicy &s,const long reached)
  {
   ZeroMemory(s);
   s.protection.reached=reached;
   s.quote=EMPTY_VALUE; s.net=EMPTY_VALUE; s.peak=EMPTY_VALUE;
   s.shortfall=EMPTY_VALUE; s.max_shortfall=EMPTY_VALUE;
  }

void VGShadowStep(CVGExitProjection &projection,const VGPlan &plan,
                  const int deepest,const int executed,const int fixed_max,const int trailing_offset,
                  const double loss_cap,const bool costs_known,const int policy,
                  const long start,const long horizon,const VGExitMarket &m,VGShadowPolicy &s,
                  const VG_PLANNING_POLICY planning_policy=LEGACY_PLAN)
  {
   if(s.status!=VG_SHADOW_OPEN) return;
   if(m.time_ms<start || (s.last>0 && m.time_ms<s.last)) return;
   if(m.time_ms>start+horizon)
     { s.status=VG_SHADOW_CENSORED; s.reason=VG_SHADOW_HORIZON; return; }
   s.rollover=s.rollover || VGShadowRollover(start,m.time_ms);
   double net;
   if(!projection.Net(m.quote,net))
     { s.status=VG_SHADOW_CENSORED; s.reason=VG_SHADOW_PROJECTION; return; }
   s.last=m.time_ms; s.quote=m.quote; s.net=net;
   s.peak=s.observed ? MathMax(s.peak,net) : net; s.observed=true;
   const VG_DIRECTION dir=plan.direction;
   if(VGBoundaryReached(plan,m.quote)) s.reason=VG_SHADOW_INVALIDATION;
   else if(loss_cap>0.0 && net<=-loss_cap) s.reason=VG_SHADOW_CAP;
   else if(s.protection.active && (double)dir*(m.quote-s.protection.stop)<=0.0)
      s.reason=VG_SHADOW_STOP;
   if(s.reason!=VG_SHADOW_NONE) { s.status=VG_SHADOW_EXIT; return; }

   if(policy==0)
     {
      // Conditional original STRUCTURAL lifecycle: same target and original
      // pivot reference/arming mathematics, but no future additions.
      double target;
      if(executed<=fixed_max && VGExitTarget(projection,plan,deepest,target) &&
         (double)dir*(m.quote-target)>=0.0 && net>0.0)
        { s.status=VG_SHADOW_EXIT; s.reason=VG_SHADOW_TP; return; }
      if(executed>fixed_max)
        {
         const long reached=VGTrailReached(plan,deepest,m.quote);
         if(reached>s.protection.reached) s.protection.reached=reached;
         double candidate,projected;
         const long index=s.protection.reached-(long)trailing_offset;
         if(index>=0 && m.tick_size>0.0 && VGTrailReference(plan,index,candidate))
           {
            candidate=MathRound(candidate/m.tick_size)*m.tick_size;
            if(VGTrailImproves(dir,s.protection.active,s.protection.stop,candidate) &&
               projection.Net(candidate,projected) &&
               VGTrailCanArm(costs_known,projected,VGExitStopValid(dir,m,candidate)))
              { s.protection.active=true; s.protection.stop=candidate; }
           }
        }
     }
   else
     {
      VGExitDecision decision;
      if(planning_policy==ADAPTIVE_17)
         VGAdaptiveExit17(projection,plan,deepest,costs_known ? VG_COST_KNOWN : VG_COST_UNAVAILABLE,
                          VGShadowPercent(policy),m,s.protection,decision);
      else VGAdaptiveExit(projection,plan,deepest,executed,fixed_max,trailing_offset,
                          costs_known,VGShadowPercent(policy),m,s.protection,decision);
      if(decision.fallback) { s.status=VG_SHADOW_EXIT; s.reason=VG_SHADOW_FALLBACK; return; }
      s.protection=decision.next;
      if(s.protection.active)
        {
         double committed;
         if(projection.Net(s.protection.stop,committed))
           {
            s.shortfall=VGProtectionShortfall(s.protection.peak*VGShadowPercent(policy)/100.0,committed);
            s.max_shortfall=VGValidNumber(s.max_shortfall) ? MathMax(s.max_shortfall,s.shortfall) : s.shortfall;
           }
        }
     }
   if(m.time_ms==start+horizon)
     { s.status=VG_SHADOW_CENSORED; s.reason=VG_SHADOW_HORIZON; }
  }

#endif
