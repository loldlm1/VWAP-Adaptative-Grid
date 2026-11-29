#ifndef VWAP_GRID_VWAP_MQH
#define VWAP_GRID_VWAP_MQH
#include "State.mqh"

// Weighted Welford population variance, adapted from VWAP_MTF_Optimized.
// Each completed M1 bar contributes one HLC3 observation weighted by tick volume.
struct VGWeightedVWAP
  {
   datetime anchor;
   double weight;
   double mean;
   double m2;
   int observations;
  };
struct VGVWAPPair
  {
   VGWeightedVWAP macro;
   VGWeightedVWAP micro;
   datetime last_closed;
  };
struct VGVWAPSnapshot
  {
   bool valid;
   datetime anchor;
   double value;
   double sigma;
   int observations;
  };

void VGResetVWAP(VGWeightedVWAP &s,const datetime anchor)
  {
   s.anchor=anchor;
   s.weight=0.0;
   s.mean=0.0;
   s.m2=0.0;
   s.observations=0;
  }

void VGResetPair(VGVWAPPair &s)
  {
   VGResetVWAP(s.macro,0);
   VGResetVWAP(s.micro,0);
   s.last_closed=0;
  }

bool VGAddWeighted(VGWeightedVWAP &s,const datetime anchor,const double price,const double weight)
  {
   if(anchor<=0 || !VGValidNumber(price) || !VGValidNumber(weight) || weight<0.0 ||
      (s.anchor>0 && anchor<s.anchor)) return false;
   if(s.anchor!=anchor) VGResetVWAP(s,anchor);
   if(weight==0.0) return true;
   const double total=s.weight+weight;
   const double delta=price-s.mean;
   const double mean=(s.weight==0.0 ? price : s.mean+(weight/total)*delta);
   const double m2=(s.weight==0.0 ? 0.0 : s.m2+weight*delta*(price-mean));
   if(!VGValidNumber(total) || !VGValidNumber(mean) || !VGValidNumber(m2)) return false;
   s.weight=total;
   s.mean=mean;
   s.m2=m2;
   s.observations++;
   return true;
  }

// Public closed-observation seam. Ascending source bars; cutoff is the open
// of the current M1 bar. Ignore the forming bar and any later observations.
// A cursor makes overlapping CopyRates windows idempotent.
bool VGApplyClosedBars(VGVWAPPair &s,const MqlRates &bars[],const int count,
                       const datetime cutoff,const ENUM_TIMEFRAMES macro_tf,
                       const ENUM_TIMEFRAMES pivot_tf)
  {
   if(cutoff<=0 || count<0 || count>ArraySize(bars)) return false;
   VGVWAPPair next;
   next=s;
   datetime previous=0;
   for(int i=0;i<count;i++)
     {
      const datetime time=bars[i].time;
      if(time<=0 || (previous>0 && time<=previous)) return false;
      previous=time;
      if(time>=cutoff) break;
      if(time<=next.last_closed) continue;
      if(time+60>cutoff || !VGValidNumber(bars[i].high) ||
         !VGValidNumber(bars[i].low) || !VGValidNumber(bars[i].close) ||
         bars[i].high<bars[i].low || bars[i].close<bars[i].low ||
         bars[i].close>bars[i].high || bars[i].tick_volume<0) return false;
      const double price=(bars[i].high+bars[i].low+bars[i].close)/3.0;
      const double weight=(double)bars[i].tick_volume;
      if(!VGAddWeighted(next.macro,VGAnchor(time,macro_tf),price,weight) ||
         !VGAddWeighted(next.micro,VGAnchor(time,pivot_tf),price,weight)) return false;
      next.last_closed=time;
     }
   s=next;
   return true;
  }

void VGSnapshot(const VGWeightedVWAP &s,const datetime time,
                const ENUM_TIMEFRAMES period,VGVWAPSnapshot &out)
  {
   out.valid=false;
   out.anchor=VGAnchor(time,period);
   out.value=EMPTY_VALUE;
   out.sigma=EMPTY_VALUE;
   out.observations=0;
   if(s.anchor!=out.anchor || out.anchor<=0 || s.weight<=0.0) return;
   const double sigma=MathSqrt(MathMax(0.0,s.m2/s.weight));
   if(!VGValidNumber(s.mean) || !VGValidNumber(sigma)) return;
   out.value=s.mean;
   out.sigma=sigma;
   out.observations=s.observations;
   out.valid=true;
  }

bool VGVolatilityReady(const VGVWAPSnapshot &micro,const datetime time,
                       const ENUM_TIMEFRAMES pivot_tf,const double tick_size)
  {
   return micro.valid && micro.anchor==VGAnchor(time,pivot_tf) &&
          micro.observations>=10 && VGValidNumber(tick_size) && tick_size>0.0 &&
          VGValidNumber(micro.sigma) && micro.sigma>=tick_size;
  }

#endif
