#ifndef VWAP_GRID_BASKET_STATE_MQH
#define VWAP_GRID_BASKET_STATE_MQH
#include "BasketMath.mqh"

enum VG_BASKET_PHASE { VG_FLAT=0, VG_OPENING=1, VG_ACTIVE=2, VG_CLOSING=3, VG_RECOVERY=4 };
struct VGBasketRecord
  {
   int schema;
   VG_BASKET_PHASE phase;
   long identity;
   VGPlan plan;
   int executed;
   int deepest;
   int reached;
   int member_count;
   ulong ids[VG_MAX_MEMBERS];
   double volumes[VG_MAX_MEMBERS];
   int levels[VG_MAX_MEMBERS];
   int filled_mask;
   int fixed_tp_max,recovery_offset,trailing_offset;
   ENUM_TIMEFRAMES macro_tf,pivot_tf,micro_tf;
   bool regime_filter;
   double loss_cap,base_lot;
   double planned_loss,planned_margin,peak_volume,peak_equity,drawdown,lowest_margin,minimum_net,maximum_net;
   int missed_mask,freeze_count;
   bool metrics_started,net_metrics_started;
   int pending_level;
   ulong pending_order;
   uint pending_retcode;
   datetime pending_time;
   ulong pending_deal;
   ulong close_ticket;
   ulong close_order;
   double close_volume;
   ulong close_identifier;
   datetime close_time;
   long close_tag;
   uint close_retcode;
   bool trailing_armed;
   long trail_reached;
   double trail_stop;
   ulong sl_pending_ticket;
   double sl_pending_stop;
  };

// Validate the durable record before it is allowed to control positions.
bool VGValidateBasketRecord(const VGBasketRecord &stored)
  {
      if(stored.schema!=4 || stored.phase<VG_FLAT ||
         stored.phase>VG_RECOVERY || stored.member_count<0 || stored.member_count>VG_MAX_MEMBERS)
         return false;
      if(stored.phase!=VG_FLAT &&
         (stored.plan.ladder.count<2 || stored.plan.ladder.count>VG_MAX_PIVOTS ||
          stored.plan.depth<1 || stored.plan.depth>VG_MAX_PIVOTS ||
          stored.plan.invalidation_index<0 || stored.plan.invalidation_index>=stored.plan.ladder.count ||
          stored.plan.start<0 || stored.plan.start>=stored.plan.ladder.count ||
          stored.executed<0 || stored.deepest<0 || stored.deepest>stored.plan.depth ||
          stored.reached<0 || stored.reached>stored.plan.depth ||
          stored.pending_level<0 || stored.pending_level>stored.plan.depth ||
          stored.fixed_tp_max<0 || stored.recovery_offset<1 || stored.trailing_offset<1 ||
          !VGValidNumber(stored.loss_cap) || stored.loss_cap<0.0 ||
          !VGValidNumber(stored.base_lot) || stored.base_lot<=0.0 ||
          stored.trail_reached< -1 || (stored.trailing_armed &&
          (!VGValidNumber(stored.trail_stop) || stored.trail_stop==0.0)) ||
          (stored.plan.direction!=VG_BUY && stored.plan.direction!=VG_SELL)))
         return false;
      if(stored.phase!=VG_FLAT)
        {
         if(stored.identity<=0 || stored.plan.depth>stored.plan.ladder.count ||
            stored.executed>stored.deepest || stored.reached<stored.deepest ||
            VGLevelIndex(stored.plan,stored.plan.depth)<0 ||
            VGLevelIndex(stored.plan,stored.plan.depth)>=stored.plan.ladder.count ||
            (int)stored.plan.direction*(VGLevelIndex(stored.plan,stored.plan.depth)-stored.plan.invalidation_index)<=0)
            return false;
         for(int i=0;i<stored.plan.ladder.count;i++)
            if(!VGValidNumber(stored.plan.ladder.prices[i]) ||
               (i>0 && stored.plan.ladder.prices[i]<=stored.plan.ladder.prices[i-1])) return false;
         int mask=0,deepest=0;
         for(int i=0;i<stored.member_count;i++)
           {
            if(stored.ids[i]==0 || stored.levels[i]<1 || stored.levels[i]>stored.plan.depth ||
               !VGValidNumber(stored.volumes[i]) || stored.volumes[i]<0.0) return false;
            for(int j=0;j<i;j++) if(stored.ids[i]==stored.ids[j]) return false;
            mask|=1<<(stored.levels[i]-1);
            deepest=(int)MathMax(deepest,stored.levels[i]);
           }
         if(mask!=stored.filled_mask || deepest!=stored.deepest ||
            VGCountLevels(mask)!=stored.executed) return false;
        }
      if(stored.phase==VG_FLAT)
         return stored.member_count==0 && stored.pending_level==0 &&
                stored.close_ticket==0 && stored.filled_mask==0;
      if(stored.pending_level>0 && (stored.pending_time<=0 || stored.pending_level<stored.deepest)) return false;
      if(stored.close_ticket!=0 &&
         (stored.close_identifier==0 || stored.close_time<=0 ||
          !VGValidNumber(stored.close_volume) || stored.close_volume<=0.0)) return false;
      if(stored.close_ticket!=0)
        {
         bool known=false;
         for(int i=0;i<stored.member_count;i++)
            if(stored.ids[i]==stored.close_identifier) known=true;
         if(!known) return false;
        }
      if(stored.trailing_armed &&
         (int)stored.plan.direction*(stored.trail_stop-VGInvalidation(stored.plan))<0.0) return false;
      return true;
  }

// Only terminal order evidence, or proof that the exact owned position is
// closed, may resolve an ambiguous close. A timeout is never sufficient.
bool VGCloseResolved(const bool order_known,const bool order_terminal,
                     const double original_volume,const double remaining,
                     const double executed,const bool has_exit,const uint retcode)
  {
   if(!VGValidNumber(original_volume) || !VGValidNumber(remaining) ||
      original_volume<=0.0 || remaining< -1e-8 || remaining>original_volume+1e-8)
      return false;
   if(order_known)
     {
      if(!order_terminal || !VGValidNumber(executed) || executed<0.0) return false;
      return (remaining<=1e-8 && has_exit) ||
             MathAbs(original_volume-remaining-executed)<1e-8 ||
             (executed==0.0 && remaining<=original_volume);
     }
   if(remaining<=1e-8 && has_exit) return true;
   return (retcode==TRADE_RETCODE_DONE || retcode==TRADE_RETCODE_DONE_PARTIAL) &&
          remaining<original_volume-1e-8 && has_exit;
  }

#endif
