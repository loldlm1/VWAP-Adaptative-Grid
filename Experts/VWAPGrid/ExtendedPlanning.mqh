#ifndef VWAP_GRID_EXTENDED_PLANNING_MQH
#define VWAP_GRID_EXTENDED_PLANNING_MQH
#include "ExtendedGeometry.mqh"
#include "Planning.mqh"

bool VGAdaptiveBudget(const double balance,const double equity,const double percent,
                      const double absolute_cap,double &budget)
  {
   budget=EMPTY_VALUE;
   if(!VGValidNumber(balance) || !VGValidNumber(equity) || balance<=0.0 || equity<=0.0) return false;
   return VGRiskBudget(MathMin(balance,equity),percent,absolute_cap,budget);
  }

bool VGBuildExtendedPlan(const VGExtendedLadder &ladder,const VGEntrySignal &signal,
                         const VGConfig &config,const int mask,VGPlan &out)
  {
   ZeroMemory(out);
   const int n=ladder.count,dir=(int)signal.direction,start=signal.pivot_index;
   if(!ladder.classified || n<2 || n>VG_EXTENDED_SLOTS || (dir!=1 && dir!=-1) ||
      start<0 || start>=n || signal.pivot!=ladder.prices[start] || config.max_grid_entries<1 ||
      config.max_grid_entries>8 || config.invalidation_offset<1 || config.recovery_offset<1 ||
      mask<=0 || (mask&1)==0 || (mask&~((1<<n)-1))!=0 || VGCountLevels(mask)>config.max_grid_entries) return false;
   const int eligible=VGExtendedEligibleMask(ladder,signal.direction);
   int depth=0;
   for(int i=0;i<n;i++)
     {
      if((mask&(1<<i))==0) continue;
      const int index=start-dir*i;
      if(index<0 || index>=n || (eligible&(1<<index))==0) return false;
      if(i>0 && (index+dir*config.recovery_offset<0 || index+dir*config.recovery_offset>=n)) return false;
      depth=i+1;
     }
   const int boundary=start-dir*(depth-1+config.invalidation_offset);
   if(boundary<0 || boundary>=n || start+dir<0 || start+dir>=n) return false;
   out.ladder.period=ladder.period; out.ladder.source=ladder.source; out.ladder.count=n;
   for(int i=0;i<n;i++) out.ladder.prices[i]=ladder.prices[i];
   out.direction=signal.direction; out.start=start; out.depth=depth;
   out.selected_mask=mask; out.invalidation_index=boundary;
   return VGValidGeometry(out);
  }

struct VGExtendedSearchReport
  {
   int expected,evaluated,pruned,unvisited,feasible,frontier_count;
   long paths_expected,paths_visited,paths_valued;
   int rejected_budget,rejected_constraint,rejected_unknown,reasons,other_rejections;
   string reject_reason[32];
   int reject_count[32];
   bool complete;
   string reason;
  };

void VGExtendedRejectReason(VGExtendedSearchReport &report,const string reason)
  {
   for(int i=0;i<report.reasons;i++)
      if(report.reject_reason[i]==reason) { report.reject_count[i]++; return; }
   if(report.reasons>=32) { report.other_rejections++; return; }
   const int i=report.reasons++;
   report.reject_reason[i]=reason; report.reject_count[i]=1;
  }

// Count is not a Pareto objective. ASE is compared only between multis.
bool VGExtendedDominates(const VGPlanResult &a,const VGPlanResult &b,const bool spacing)
  {
   if(a.loss>b.loss || a.peak_lots>b.peak_lots || a.rbr>b.rbr || a.nrd>b.nrd ||
      a.nsc<b.nsc || (spacing && a.ase>b.ase)) return false;
   return a.loss<b.loss || a.peak_lots<b.peak_lots || a.rbr<b.rbr || a.nrd<b.nrd ||
          a.nsc>b.nsc || (spacing && a.ase<b.ase);
  }

bool VGExtendedBetter(const VGPlanResult &a,const VGPlanResult &b)
  {
   if(a.nsc!=b.nsc) return a.nsc>b.nsc;
   if(a.nrd!=b.nrd) return a.nrd<b.nrd;
   if(a.rbr!=b.rbr) return a.rbr<b.rbr;
   if(a.loss!=b.loss) return a.loss<b.loss;
   if(a.peak_lots!=b.peak_lots) return a.peak_lots<b.peak_lots;
   const int ac=VGPlannedCount(a.plan),bc=VGPlannedCount(b.plan);
   if(ac!=bc) return ac<bc;
   return VGGeometryIndexBefore(a.plan,b.plan);
  }

bool VGExtendedComparable(const VGPlanResult &r)
  {
   return VGGeometryComparable(r,VGPlannedCount(r.plan)>1) &&
          VGValidNumber(r.nsc) && r.nsc>=0.0 && r.loss>=0.0 && r.peak_lots>0.0 &&
          r.rbr>=0.0 && r.nrd>=0.0 && (VGPlannedCount(r.plan)==1 ? r.ase==EMPTY_VALUE : r.ase>=0.0);
  }

// Observational sample only: first feasible mask per cardinality, smallest
// mask excluded from the final frontier, and incumbent. Fixed memory; no
// candidate is revalued and the sample is never consulted by selection.
#define VG_RESEARCH_CANDIDATES 10
struct VGResearchUniverse
  {
   bool complete;
   int count;
   VGPlanResult items[VG_RESEARCH_CANDIDATES];
   bool on_frontier[VG_RESEARCH_CANDIDATES];
  };
struct VGResearchSample
  {
   bool enabled,has_outside;
   bool present[8];
   VGPlanResult by_count[8],outside;
  };
void VGResearchCollect(VGResearchSample &sample,const VGPlanResult &candidate)
  {
   if(!sample.enabled) return;
   const int slot=VGPlannedCount(candidate.plan)-1;
   if(slot>=0 && slot<8 && !sample.present[slot])
     { sample.present[slot]=true; sample.by_count[slot]=candidate; }
  }
void VGResearchExcluded(VGResearchSample &sample,const VGPlanResult &candidate)
  {
   if(sample.enabled && (!sample.has_outside || VGPlanMask(candidate.plan)<VGPlanMask(sample.outside.plan)))
     { sample.has_outside=true; sample.outside=candidate; }
  }
void VGResearchAppend(VGResearchUniverse &out,const VGPlanResult &candidate,const VGPlanResult &frontier[])
  {
   const int mask=VGPlanMask(candidate.plan);
   for(int i=0;i<out.count;i++) if(VGPlanMask(out.items[i].plan)==mask) return;
   if(out.count>=VG_RESEARCH_CANDIDATES) return;
   const int slot=out.count++;
   out.items[slot]=candidate;
   out.on_frontier[slot]=false;
   for(int i=0;i<ArraySize(frontier);i++) if(VGPlanMask(frontier[i].plan)==mask)
     { out.on_frontier[slot]=true; break; }
  }

// An incremental exact frontier avoids retaining dominated candidates.
// A singleton is handled separately because ASE is undefined for it.
bool VGInsertExtendedFrontier(const VGPlanResult &candidate,VGPlanResult &frontier[],VGResearchSample &sample)
  {
   const int n=ArraySize(frontier);
   for(int i=0;i<n;i++) if(VGExtendedDominates(frontier[i],candidate,true))
     { VGResearchExcluded(sample,candidate); return true; }
   int kept=0;
   for(int i=0;i<n;i++)
      if(!VGExtendedDominates(candidate,frontier[i],true))
        { if(kept!=i) frontier[kept]=frontier[i]; kept++; }
      else VGResearchExcluded(sample,frontier[i]);
   if(ArrayResize(frontier,kept+1,64)!=kept+1) return false;
   frontier[kept]=candidate;
   return true;
  }

// Full search over eligible structural masks, including every skipped-fill
// subsequence in the shared evaluator. Unknown valuations abort the selection.
bool VGSelectExtendedPlan(CVGPlanningMarket &market,const VGPlanningContext &context,
                          const VGExtendedLadder &ladder,const VGEntrySignal &signal,
                          const VGConfig &config,const double budget,VGPlanResult &selected,
                          VGPlanResult &frontier[],VGExtendedSearchReport &report,
                          const bool observe,VGResearchUniverse &universe)
  {
   ZeroMemory(universe);
   VGResearchSample sample; ZeroMemory(sample); sample.enabled=observe;
   ZeroMemory(report); ZeroMemory(selected); ArrayResize(frontier,0);
   report.reason="INVALID_CONTEXT";
   if(!context.adaptive17 || !context.costs_known || !context.ledger_known ||
      !VGValidNumber(budget) || budget<=0.0 || !ladder.classified || !VGValidNumber(ladder.sigma) ||
      ladder.sigma<=0.0 || ladder.count<2 || ladder.count>VG_EXTENDED_SLOTS ||
      config.max_grid_entries<1 || config.max_grid_entries>8 ||
      signal.pivot_index<0 || signal.pivot_index>=ladder.count ||
      (signal.direction!=VG_BUY && signal.direction!=VG_SELL)) return false;
   const int dir=(int)signal.direction,start=signal.pivot_index;
   const int adverse=dir>0 ? start : ladder.count-1-start;
   const int absolute=VGExtendedEligibleMask(ladder,signal.direction);
   if((absolute&(1<<start))==0) return false;
   int eligible=0;
   for(int i=0;i<=adverse;i++) if((absolute&(1<<(start-dir*i)))!=0) eligible|=1<<i;
   // Enumerate the finite opportunity universe, including masks that will
   // be structurally rejected because no distinct invalidation remains.
   const int limit=context.cost_bootstrap ? 2 : 1<<(adverse+1);
   for(int mask=1;mask<limit;mask+=2)
      if((mask&~eligible)==0 && VGCountLevels(mask)<=config.max_grid_entries) report.expected++;
   VGPlanningContext c=context; c.geometry_sigma=ladder.sigma;
   if(c.cost_bootstrap) c.base=c.minimum;
   VGPlanResult singleton; ZeroMemory(singleton); bool single=false;
   for(int mask=1;mask<limit;mask+=2)
     {
      if((mask&~eligible)!=0 || VGCountLevels(mask)>config.max_grid_entries) continue;
      VGPlan plan;
      if(!VGBuildExtendedPlan(ladder,signal,config,mask,plan)) { report.pruned++; VGExtendedRejectReason(report,"STRUCTURAL_MASK_INFEASIBLE"); continue; }
      VGPlanResult candidate;
      const bool valid=VGEvaluatePlan(market,c,plan,1,budget,true,candidate);
      report.evaluated++;
      report.paths_expected+=candidate.expected; report.paths_visited+=candidate.visited; report.paths_valued+=candidate.valued;
      if(!valid)
        {
         VGExtendedRejectReason(report,candidate.reason);
         if(candidate.status==VG_PLAN_BUDGET) { report.rejected_budget++; continue; }
         if(candidate.status==VG_PLAN_CONSTRAINT) { report.rejected_constraint++; continue; }
         report.rejected_unknown++;
         report.reason=candidate.reason;
         report.unvisited=report.expected-report.evaluated-report.pruned;
         ArrayResize(frontier,0); return false;
        }
      if(!VGExtendedComparable(candidate))
        {
         report.reason="INCOMPLETE_METRICS"; report.rejected_unknown++; VGExtendedRejectReason(report,report.reason);
         report.unvisited=report.expected-report.evaluated-report.pruned;
         ArrayResize(frontier,0); return false;
        }
      report.feasible++;
      VGResearchCollect(sample,candidate);
      if(mask==1) { singleton=candidate; single=true; continue; }
      if(single && VGExtendedDominates(singleton,candidate,false))
        { VGResearchExcluded(sample,candidate); continue; }
      if(!VGInsertExtendedFrontier(candidate,frontier,sample))
        {
         report.reason="FRONTIER_ALLOCATION_FAILED";
         report.unvisited=report.expected-report.evaluated-report.pruned;
         ArrayResize(frontier,0); return false;
        }
     }
   bool single_survives=single;
   if(single) for(int i=0;i<ArraySize(frontier);i++)
      if(VGExtendedDominates(frontier[i],singleton,false)) { single_survives=false; VGResearchExcluded(sample,singleton); break; }
   if(single_survives)
     {
      const int n=ArraySize(frontier);
      if(ArrayResize(frontier,n+1,64)!=n+1)
        { report.reason="FRONTIER_ALLOCATION_FAILED"; ArrayResize(frontier,0); return false; }
      frontier[n]=singleton;
     }
   report.unvisited=report.expected-report.evaluated-report.pruned;
   report.complete=report.unvisited==0;
   report.frontier_count=ArraySize(frontier);
   universe.complete=observe && report.complete;
   if(!report.complete || report.frontier_count==0) { report.reason="NO_FEASIBLE_COMPLETE_PLAN"; return false; }
   selected=frontier[0];
   for(int i=1;i<report.frontier_count;i++) if(VGExtendedBetter(frontier[i],selected)) selected=frontier[i];
   if(universe.complete)
     {
      VGResearchAppend(universe,selected,frontier);
      if(sample.present[0]) VGResearchAppend(universe,sample.by_count[0],frontier);
      if(sample.has_outside) VGResearchAppend(universe,sample.outside,frontier);
      for(int i=1;i<8;i++) if(sample.present[i]) VGResearchAppend(universe,sample.by_count[i],frontier);
     }
   report.reason="COMPLETE_FRONTIER";
   return true;
  }
// Existing callers keep the same public seam and exact incumbent ranking.
bool VGSelectExtendedPlan(CVGPlanningMarket &market,const VGPlanningContext &context,
                          const VGExtendedLadder &ladder,const VGEntrySignal &signal,
                          const VGConfig &config,const double budget,VGPlanResult &selected,
                          VGPlanResult &frontier[],VGExtendedSearchReport &report)
  {
   VGResearchUniverse unused;
   return VGSelectExtendedPlan(market,context,ladder,signal,config,budget,selected,frontier,report,false,unused);
  }
#endif
