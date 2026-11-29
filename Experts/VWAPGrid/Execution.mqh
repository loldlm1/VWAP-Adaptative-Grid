#ifndef VWAP_GRID_EXECUTION_MQH
#define VWAP_GRID_EXECUTION_MQH
#include "BasketMath.mqh"

// Never infer a confirmed server stop from a successful request alone.
bool VGExecutionStopConfirmed(const VG_DIRECTION direction,const double actual,
                              const double target,const double tolerance)
  {
   return (direction==VG_BUY || direction==VG_SELL) && VGValidNumber(actual) &&
          VGValidNumber(target) && actual!=0.0 && target!=0.0 &&
          VGValidNumber(tolerance) && tolerance>=0.0 &&
          (double)direction*(actual-target)>=-tolerance;
  }

// All members are same-symbol, same-direction, positively owned exposure.
// Largest volume reduces the most residual directional exposure first.
int VGExecutionMember(const VGExposure &legs[],const int count,const bool syncing,
                      const VG_DIRECTION direction,const double target,const double tolerance)
  {
   if(count<1 || count>ArraySize(legs) || count>VG_MAX_MEMBERS) return -1;
   int best=-1;
   for(int i=0;i<count;i++)
     {
      if(legs[i].ticket==0 || legs[i].identifier==0 ||
         !VGValidNumber(legs[i].volume) || legs[i].volume<=0.0) continue;
      if(syncing && VGExecutionStopConfirmed(direction,legs[i].stop,target,tolerance)) continue;
      if(best<0 || legs[i].volume>legs[best].volume+1e-9 ||
         (MathAbs(legs[i].volume-legs[best].volume)<=1e-9 &&
          legs[i].identifier<legs[best].identifier)) best=i;
     }
   return best;
  }

// A synchronous DONE is necessary but never sufficient for a burst.
// Partial, rejected or ambiguous results stop the burst even if some
// exposure disappeared. The normal next callback reconciles the intent.
bool VGExecutionCloseProgress(const bool sent,const uint retcode,const bool reconciled,
                              const bool pending,const double before,const double after)
  {
   return sent && retcode==TRADE_RETCODE_DONE && reconciled && !pending &&
          VGValidNumber(before) && VGValidNumber(after) && after>=0.0 &&
          before-after>1e-9;
  }

bool VGExecutionSLProgress(const bool sent,const uint retcode,const bool confirmed)
  {
   return sent && (retcode==TRADE_RETCODE_DONE || retcode==TRADE_RETCODE_NO_CHANGES) && confirmed;
  }

#endif
