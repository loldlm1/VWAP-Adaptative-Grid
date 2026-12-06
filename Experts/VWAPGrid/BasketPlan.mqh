#ifndef VWAP_GRID_BASKET_PLAN_MQH
#define VWAP_GRID_BASKET_PLAN_MQH
#include "Signals.mqh"

struct VGPlanV6
  {
   VGLegacyPivotLadder ladder;
   VG_DIRECTION direction;
   int start;
   int depth;
   int invalidation_index;
  };

struct VGPlanV7
  {
   VGLegacyPivotLadder ladder;
   VG_DIRECTION direction;
   int start;
   int depth;
   int invalidation_index;
   int selected_mask;
  };

struct VGPlan
  {
   VGPivotLadder ladder;
   VG_DIRECTION direction;
   int start;
   int depth;
   int invalidation_index;
   int selected_mask; // Zero encodes the original contiguous geometry.
  };

int VGLevelIndex(const VGPlan &plan,const int level)
  {
   if(level<1 || level>plan.depth) return -1;
   return plan.start-(int)plan.direction*(level-1);
  }

// Historical serialized plan helpers. Do not add fields to VGPlanV6.
int VGLevelIndex(const VGPlanV6 &plan,const int level)
  {
   if(level<1 || level>plan.depth) return -1;
   return plan.start-(int)plan.direction*(level-1);
  }

double VGInvalidation(const VGPlanV6 &plan)
  {
   return plan.ladder.prices[plan.invalidation_index];
  }

int VGPlanMask(const VGPlan &plan)
  {
   if(plan.depth<1 || plan.depth>VG_MAX_PIVOTS) return 0;
   return plan.selected_mask==0 ? (1<<plan.depth)-1 : plan.selected_mask;
  }

bool VGLevelSelected(const VGPlan &plan,const int level)
  {
   return level>=1 && level<=plan.depth && level<=VG_MAX_PIVOTS &&
          (VGPlanMask(plan)&(1<<(level-1)))!=0;
  }

int VGPlannedCount(const VGPlan &plan)
  {
   int count=0;
   for(int level=1;level<=plan.depth && level<=VG_MAX_PIVOTS;level++)
      if(VGLevelSelected(plan,level)) count++;
   return count;
  }

bool VGValidGeometry(const VGPlan &plan)
  {
   if(plan.depth<1 || plan.depth>VG_MAX_PIVOTS || plan.selected_mask<0) return false;
   const int mask=VGPlanMask(plan);
   return (mask&1)!=0 && (mask&(1<<(plan.depth-1)))!=0 &&
          (mask&~((1<<plan.depth)-1))==0;
  }

void VGUpgradePlan(const VGPlanV6 &old,VGPlan &out)
  {
   ZeroMemory(out);
   out.ladder.period=old.ladder.period;
   out.ladder.source=old.ladder.source;
   out.ladder.count=old.ladder.count;
   for(int i=0;i<VG_LEGACY_MAX_PIVOTS;i++) out.ladder.prices[i]=old.ladder.prices[i];
   out.direction=old.direction;
   out.start=old.start;
   out.depth=old.depth;
   out.invalidation_index=old.invalidation_index;
   // Zero is the exact contiguous representation; no historical sparse entries.
  }

int VGRecoveryIndex(const VGPlan &plan,const int level,const int offset)
  {
   const int entry=VGLevelIndex(plan,level);
   if(entry<0 || offset<1) return -1;
   const int index=entry+(int)plan.direction*offset;
   return index>=0 && index<plan.ladder.count ? index : -1;
  }

bool VGBuildPlan(const VGPivotLadder &ladder,const VGEntrySignal &signal,
                 const VGConfig &config,VGPlan &out)
  {
   ZeroMemory(out);
   if(ladder.count<2 || ladder.count>VG_LEGACY_MAX_PIVOTS ||
      signal.pivot_index<0 || signal.pivot_index>=ladder.count ||
      (signal.direction!=VG_BUY && signal.direction!=VG_SELL) ||
      signal.pivot!=ladder.prices[signal.pivot_index]) return false;
   const int dir=(int)signal.direction;
   const int adverse=(dir>0 ? signal.pivot_index : ladder.count-1-signal.pivot_index);
   const int favorable=ladder.count-1-adverse;
   if(config.invalidation_offset<1 || config.max_levels<1 ||
      adverse<config.invalidation_offset || favorable<1) return false;
   int depth=(int)MathMin(config.max_levels,adverse-config.invalidation_offset+1);
   out.ladder=ladder;
   out.direction=signal.direction;
   out.start=signal.pivot_index;
   for(;depth>=1;depth--)
     {
      out.depth=depth;
      out.invalidation_index=out.start-dir*(depth-1+config.invalidation_offset);
      if(depth>config.fixed_tp_max && favorable<2) continue;
      bool valid=true;
      for(int level=2;level<=depth;level++)
         if(VGRecoveryIndex(out,level,config.recovery_offset)<0) { valid=false; break; }
      if(valid) return true;
     }
   out.depth=0;
   return false;
  }

// Build one explicitly selected geometry; the existing contiguous builder is unchanged.
bool VGBuildGeometry(const VGPivotLadder &ladder,const VGEntrySignal &signal,
                     const VGConfig &config,const int mask,VGPlan &out)
  {
   ZeroMemory(out);
   if(mask<=0 || (mask&1)==0 || (mask&~((1<<VG_MAX_PIVOTS)-1))!=0 ||
      ladder.count<2 || ladder.count>VG_LEGACY_MAX_PIVOTS ||
      signal.pivot_index<0 || signal.pivot_index>=ladder.count ||
      (signal.direction!=VG_BUY && signal.direction!=VG_SELL) ||
      signal.pivot!=ladder.prices[signal.pivot_index] ||
      config.invalidation_offset<1 || config.max_levels<1) return false;
   int depth=0,count=0;
   for(int i=0;i<VG_MAX_PIVOTS;i++)
      if((mask&(1<<i))!=0) { depth=i+1; count++; }
   const int dir=(int)signal.direction;
   const int adverse=(dir>0 ? signal.pivot_index : ladder.count-1-signal.pivot_index);
   const int favorable=ladder.count-1-adverse;
   if(count>config.max_levels || depth-1>adverse-config.invalidation_offset ||
      favorable<1 || (count>config.fixed_tp_max && favorable<2)) return false;
   out.ladder=ladder; out.direction=signal.direction; out.start=signal.pivot_index;
   out.depth=depth; out.selected_mask=mask;
   out.invalidation_index=out.start-dir*(depth-1+config.invalidation_offset);
   for(int level=2;level<=depth;level++)
      if(VGLevelSelected(out,level) && VGRecoveryIndex(out,level,config.recovery_offset)<0)
         return false;
   return VGValidGeometry(out);
  }

double VGInvalidation(const VGPlan &plan)
  {
   return plan.ladder.prices[plan.invalidation_index];
  }

bool VGBoundaryReached(const VGPlan &plan,const double close_quote)
  {
   return (plan.direction==VG_BUY ? close_quote<=VGInvalidation(plan) :
                                   close_quote>=VGInvalidation(plan));
  }

// No order may silently round an unaffordable recovery requirement downward.
bool VGRoundVolumeUp(const double required,const double minimum,const double maximum,
                     const double step,double &volume)
  {
   volume=0.0;
   if(!VGValidNumber(required) || !VGValidNumber(minimum) || !VGValidNumber(maximum) ||
      !VGValidNumber(step) || required<0.0 || minimum<=0.0 || maximum<minimum || step<=0.0)
      return false;
   const double steps=MathMax(0.0,MathCeil((MathMax(required,minimum)-minimum)/step-1e-9));
   volume=NormalizeDouble(minimum+steps*step,8);
   return volume>=minimum-1e-9 && volume<=maximum+1e-9 && volume+1e-9>=required;
  }

bool VGRecoveryVolume(const double existing_net,const double gain_per_lot,const double base,
                      const double minimum,const double maximum,const double step,double &volume)
  {
   if(!VGValidNumber(existing_net) || !VGValidNumber(gain_per_lot) ||
      !VGValidNumber(base) || base<0.0 || gain_per_lot<=0.0) return false;
   const double needed=MathMax(base,MathMax(0.0,-existing_net/gain_per_lot));
   if(!VGRoundVolumeUp(needed,minimum,maximum,step,volume)) return false;
   return existing_net+volume*gain_per_lot>=-1e-8;
  }

// Select the last eligible crossed level in the direction of displacement.
// Structural indices grow in the adverse direction for both BUY and SELL.
// Once a deeper fill is confirmed all lower indices are permanently retired.
int VGSelectCrossedAddition(const VGPlan &plan,const int deepest,
                           const double previous,const double current)
  {
   if(!VGValidNumber(previous) || !VGValidNumber(current) || previous==current ||
      deepest<1 || deepest>=plan.depth) return 0;
   int chosen=0;
   double price=0.0;
   for(int level=deepest+1;level<=plan.depth;level++)
     {
      if(!VGLevelSelected(plan,level)) continue;
      const int index=VGLevelIndex(plan,level);
      if(index<0 || index>=plan.ladder.count) continue;
      const double p=plan.ladder.prices[index];
      const bool crossed=(current<previous ? previous>p && current<=p :
                                               previous<p && current>=p);
      if(crossed && (chosen==0 || (current<previous ? p<price : p>price)))
        { chosen=level; price=p; }
     }
   return chosen;
  }

int VGReachedDepth(const VGPlan &plan,const double quote)
  {
   int depth=0;
   for(int i=1;i<=plan.depth;i++)
     {
      const double p=plan.ladder.prices[VGLevelIndex(plan,i)];
      if(plan.direction==VG_BUY ? quote<=p : quote>=p) depth=i;
     }
   return depth;
  }

bool VGWithinLossCap(const double net,const double cap)
  {
   return VGValidNumber(net) && VGValidNumber(cap) && cap>=0.0 &&
          (cap==0.0 || net>=-cap);
  }

// Orient the frozen real ladder from adverse to favorable for either side.
// Synthetic prices exist only beyond the last favorable reference.
bool VGTrailReference(const VGPlan &plan,const long index,double &price)
  {
   price=EMPTY_VALUE;
   const int n=plan.ladder.count;
   if(index<0 || n<2 || n>VG_MAX_PIVOTS ||
      (plan.direction!=VG_BUY && plan.direction!=VG_SELL)) return false;
   const int dir=(int)plan.direction;
   if(index<n)
     {
      price=plan.ladder.prices[dir>0 ? (int)index : n-1-(int)index];
      return VGValidNumber(price);
     }
   const double last=plan.ladder.prices[dir>0 ? n-1 : 0];
   const double prior=plan.ladder.prices[dir>0 ? n-2 : 1];
   const double spacing=MathAbs(last-prior);
   if(!VGValidNumber(spacing) || spacing<=0.0) return false;
   price=last+(double)dir*(double)(index-(n-1))*spacing;
   return VGValidNumber(price);
  }

long VGTrailReached(const VGPlan &plan,const int deepest,const double close_quote)
  {
   const int n=plan.ladder.count;
   const int entry=VGLevelIndex(plan,deepest);
   if(entry<0 || entry>=n || n<2 || n>VG_MAX_PIVOTS ||
      !VGValidNumber(close_quote)) return -1;
   const int dir=(int)plan.direction;
   const int origin=(dir>0 ? entry : n-1-entry);
   long reached=-1;
   for(int j=origin+1;j<n;j++)
     {
      double p;
      if(!VGTrailReference(plan,j,p)) return -1;
      if(dir>0 ? close_quote>=p : close_quote<=p) reached=j;
      else break;
     }
   if(reached!=n-1) return reached;
   double last,prior;
   if(!VGTrailReference(plan,n-1,last) || !VGTrailReference(plan,n-2,prior)) return -1;
   const double spacing=MathAbs(last-prior);
   if(spacing<=0.0) return -1;
   const double steps=MathFloor(MathMax(0.0,(double)dir*(close_quote-last)/spacing)+1e-9);
   // The double representation must retain integral reference steps.
   if(!VGValidNumber(steps) || steps>9007199254740000.0) return -1;
   return (long)(n-1)+(long)steps;
  }

bool VGTrailImproves(const VG_DIRECTION direction,const bool armed,const double current,
                     const double candidate)
  {
   if(!VGValidNumber(candidate) || candidate==0.0) return false;
   if(direction!=VG_BUY && direction!=VG_SELL) return false;
   if(!armed) return true;
   return VGValidNumber(current) && (direction==VG_BUY ? candidate>current : candidate<current);
  }

bool VGTrailCanArm(const bool costs_known,const double projected_net,const bool broker_valid)
  {
   return costs_known && VGValidNumber(projected_net) && projected_net>=0.0 && broker_valid;
  }

#endif
