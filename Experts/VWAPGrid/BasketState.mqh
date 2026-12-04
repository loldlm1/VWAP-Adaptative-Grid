#ifndef VWAP_GRID_BASKET_STATE_MQH
#define VWAP_GRID_BASKET_STATE_MQH
#include "BasketMath.mqh"
#include "ExtendedGeometry.mqh"

enum VG_BASKET_PHASE { VG_FLAT=0, VG_OPENING=1, VG_ACTIVE=2, VG_CLOSING=3, VG_RECOVERY=4 };
struct VGBasketRecordV4
  {
   int schema;
   VG_BASKET_PHASE phase;
   long identity;
   VGPlanV6 plan;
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

struct VGBasketRecordV5
  {
   int schema;
   VG_BASKET_PHASE phase;
   long identity;
   VGPlanV6 plan;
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
   VG_EXIT_POLICY exit_policy;
   double profit_lock_percent;
   bool profit_active;
   VG_ACTIVATION_ROUTE activation_route;
   long activation_ms;
   double profit_peak;
  };

struct VGBasketRecordV6
  {
   int schema;
   VG_BASKET_PHASE phase;
   long identity;
   VGPlanV6 plan;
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
   VG_EXIT_POLICY exit_policy;
   double profit_lock_percent;
   bool profit_active;
   VG_ACTIVATION_ROUTE activation_route;
   long activation_ms;
   double profit_peak;
   VG_PLANNING_POLICY planning_policy;
   double initiation_equity,risk_percent,original_cap,risk_budget,initial_risk;
   bool initial_risk_known,initial_cost_known;
   int structural_max;
  };

struct VGBasketRecordV7
  {
   int schema;
   VG_BASKET_PHASE phase;
   long identity;
   VGPlanV7 plan;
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
   VG_EXIT_POLICY exit_policy;
   double profit_lock_percent;
   bool profit_active;
   VG_ACTIVATION_ROUTE activation_route;
   long activation_ms;
   double profit_peak;
   VG_PLANNING_POLICY planning_policy;
   double initiation_equity,risk_percent,original_cap,risk_budget,initial_risk;
   bool initial_risk_known,initial_cost_known;
   int structural_max;
   VG_PLANNING_POLICY requested_policy;
   VG_GEOMETRY_RULE geometry_rule;
   VG_GEOMETRY_FALLBACK geometry_fallback;
   bool prefer_multi_entry,volatility_ready,geometry_metrics_known;
   int geometry_entry_cap,geometry_invalidation_offset;
   double planning_sigma,geometry_rbr,geometry_nrd,geometry_nsc,geometry_ase,geometry_peak_lots;
  };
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
   VG_EXIT_POLICY exit_policy;
   double profit_lock_percent;
   bool profit_active;
   VG_ACTIVATION_ROUTE activation_route;
   long activation_ms;
   double profit_peak;
   VG_PLANNING_POLICY planning_policy;
   double initiation_equity,risk_percent,original_cap,risk_budget,initial_risk;
   bool initial_risk_known,initial_cost_known;
   int structural_max;
   VG_PLANNING_POLICY requested_policy;
   VG_GEOMETRY_RULE geometry_rule;
   VG_GEOMETRY_FALLBACK geometry_fallback;
   bool prefer_multi_entry,volatility_ready,geometry_metrics_known;
   int geometry_entry_cap,geometry_invalidation_offset;
   double planning_sigma,geometry_rbr,geometry_nrd,geometry_nsc,geometry_ase,geometry_peak_lots;
   int profile; // -1 for migrated legacy records
   bool custom_profile,recovery_only,reservation_known;
   double reserved_risk;
   VGExtendedLadder extended;
   VG_COST_QUALITY initial_cost_quality;
   double pending_volume,pending_price; // durable pre-send intent, only required for ADAPTIVE_17
   double entry_deviation;
  };

// Validate the durable record before it is allowed to control positions.
bool VGValidateBasketRecordV4(const VGBasketRecordV4 &stored)
  {
      if(stored.schema!=4 || stored.phase<VG_FLAT ||
         stored.phase>VG_RECOVERY || stored.member_count<0 || stored.member_count>VG_MAX_MEMBERS)
         return false;
      if(stored.phase!=VG_FLAT &&
         (stored.plan.ladder.count<2 || stored.plan.ladder.count>VG_LEGACY_MAX_PIVOTS ||
          stored.plan.depth<1 || stored.plan.depth>VG_LEGACY_MAX_PIVOTS ||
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

bool VGValidateBasketRecordV5(const VGBasketRecordV5 &stored)
  {
      if(stored.schema!=5 || stored.phase<VG_FLAT ||
         stored.phase>VG_RECOVERY || stored.member_count<0 || stored.member_count>VG_MAX_MEMBERS)
         return false;
      if(stored.exit_policy!=STRUCTURAL && stored.exit_policy!=ADAPTIVE) return false;
      if(stored.exit_policy==ADAPTIVE && (!VGValidNumber(stored.profit_lock_percent) ||
         stored.profit_lock_percent<=0.0 || stored.profit_lock_percent>=100.0)) return false;
      if(stored.profit_active && (stored.exit_policy!=ADAPTIVE || !stored.trailing_armed ||
         stored.activation_ms<=0 || !VGValidNumber(stored.profit_peak) || stored.profit_peak<0.0 ||
         (stored.activation_route!=VG_ACT_MONEY && stored.activation_route!=VG_ACT_STRUCTURE) ||
         stored.phase==VG_FLAT || stored.pending_level!=0)) return false;
      if(!stored.profit_active && (stored.activation_route!=VG_ACT_NONE || stored.activation_ms!=0)) return false;
      if(stored.exit_policy==ADAPTIVE && stored.trailing_armed!=stored.profit_active) return false;
      if(stored.phase!=VG_FLAT &&
         (stored.plan.ladder.count<2 || stored.plan.ladder.count>VG_LEGACY_MAX_PIVOTS ||
          stored.plan.depth<1 || stored.plan.depth>VG_LEGACY_MAX_PIVOTS ||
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

bool VGValidateBasketRecordV6(const VGBasketRecordV6 &stored)
  {
      if(stored.schema!=6 || stored.phase<VG_FLAT ||
         stored.phase>VG_RECOVERY || stored.member_count<0 || stored.member_count>VG_MAX_MEMBERS)
         return false;
      if(stored.planning_policy!=LEGACY_PLAN && stored.planning_policy!=RISK_NORMALIZED) return false;
      if(stored.phase!=VG_FLAT)
        {
         if(stored.initial_risk_known && (!VGValidNumber(stored.initial_risk) || stored.initial_risk<0.0)) return false;
         if(stored.structural_max!=0 && (stored.structural_max<stored.plan.depth || stored.structural_max>7)) return false;
         if(stored.planning_policy==RISK_NORMALIZED)
           {
            double expected;
            if(!VGRiskBudget(stored.initiation_equity,stored.risk_percent,stored.original_cap,expected) ||
               stored.risk_budget!=expected || stored.loss_cap!=stored.risk_budget ||
               !stored.initial_risk_known || stored.initial_risk>stored.risk_budget ||
               stored.structural_max<stored.plan.depth) return false;
           }
         else if(stored.risk_budget!=0.0 || stored.risk_percent!=0.0 || stored.initiation_equity!=0.0 ||
                 stored.original_cap!=stored.loss_cap) return false;
        }
      if(stored.exit_policy!=STRUCTURAL && stored.exit_policy!=ADAPTIVE) return false;
      if(stored.exit_policy==ADAPTIVE && (!VGValidNumber(stored.profit_lock_percent) ||
         stored.profit_lock_percent<=0.0 || stored.profit_lock_percent>=100.0)) return false;
      if(stored.profit_active && (stored.exit_policy!=ADAPTIVE || !stored.trailing_armed ||
         stored.activation_ms<=0 || !VGValidNumber(stored.profit_peak) || stored.profit_peak<0.0 ||
         (stored.activation_route!=VG_ACT_MONEY && stored.activation_route!=VG_ACT_STRUCTURE) ||
         stored.phase==VG_FLAT || stored.pending_level!=0)) return false;
      if(!stored.profit_active && (stored.activation_route!=VG_ACT_NONE || stored.activation_ms!=0)) return false;
      if(stored.exit_policy==ADAPTIVE && stored.trailing_armed!=stored.profit_active) return false;
      if(stored.phase!=VG_FLAT &&
         (stored.plan.ladder.count<2 || stored.plan.ladder.count>VG_LEGACY_MAX_PIVOTS ||
          stored.plan.depth<1 || stored.plan.depth>VG_LEGACY_MAX_PIVOTS ||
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

bool VGValidateBasketRecord(const VGBasketRecord &stored)
  {
      if(stored.schema!=8 || stored.phase<VG_FLAT ||
         stored.phase>VG_RECOVERY || stored.member_count<0 || stored.member_count>VG_MAX_MEMBERS)
         return false;
      if(stored.planning_policy!=LEGACY_PLAN && stored.planning_policy!=RISK_NORMALIZED &&
         stored.planning_policy!=RECOVERY_EFFICIENT && stored.planning_policy!=ADAPTIVE_17) return false;
      if(stored.requested_policy!=stored.planning_policy &&
         !(stored.requested_policy==RECOVERY_EFFICIENT && stored.planning_policy==RISK_NORMALIZED))
         return false;
      const bool extended=stored.planning_policy==ADAPTIVE_17;
      if(stored.reservation_known && (!VGValidNumber(stored.reserved_risk) || stored.reserved_risk<0.0)) return false;
      if(extended && stored.phase!=VG_FLAT)
        {
         if(stored.requested_policy!=ADAPTIVE_17 || stored.exit_policy!=ADAPTIVE || !stored.regime_filter ||
            !stored.reservation_known || stored.reserved_risk<stored.initial_risk || !stored.extended.classified ||
            stored.extended.count!=stored.plan.ladder.count || stored.extended.count<2 || stored.extended.count>VG_MAX_PIVOTS ||
            stored.profile<0 || stored.profile>1 || stored.geometry_entry_cap<1 || stored.geometry_entry_cap>8 ||
            stored.geometry_invalidation_offset<1 || !stored.geometry_metrics_known ||
            !VGValidNumber(stored.entry_deviation) || stored.entry_deviation<=0.0 ||
            (stored.initial_cost_quality!=VG_COST_KNOWN && stored.initial_cost_quality!=VG_COST_PROVISIONAL) ||
            stored.initial_cost_known!=(stored.initial_cost_quality==VG_COST_KNOWN) ||
            (stored.pending_level>0 && (!VGValidNumber(stored.pending_volume) || stored.pending_volume<=0.0 ||
                                      !VGValidNumber(stored.pending_price) || stored.pending_price<=0.0)) ||
            !VGValidNumber(stored.geometry_rbr) || stored.geometry_rbr<0.0 ||
            !VGValidNumber(stored.geometry_nrd) || stored.geometry_nrd<0.0 ||
            !VGValidNumber(stored.geometry_nsc) || stored.geometry_nsc<0.0 ||
            !VGValidNumber(stored.geometry_peak_lots) || stored.geometry_peak_lots<=0.0 ||
            (VGPlannedCount(stored.plan)==1 ? stored.geometry_ase!=EMPTY_VALUE :
             (!VGValidNumber(stored.geometry_ase) || stored.geometry_ase<0.0)) ||
            !VGValidNumber(stored.planning_sigma) || stored.planning_sigma<=0.0 ||
            stored.extended.sigma!=stored.planning_sigma || stored.extended.period!=stored.plan.ladder.period ||
            stored.extended.source!=stored.plan.ladder.source || stored.plan.selected_mask==0 ||
            VGPlannedCount(stored.plan)>stored.geometry_entry_cap ||
            (int)stored.plan.direction*(VGLevelIndex(stored.plan,stored.plan.depth)-stored.plan.invalidation_index)!=stored.geometry_invalidation_offset ||
            (stored.recovery_only && stored.pending_level>0 && stored.deepest>0 && stored.pending_level>stored.deepest)) return false;
         if(!VGValidNumber(stored.extended.tick_size) || stored.extended.tick_size<=0.0 ||
            !VGValidNumber(stored.extended.vwap) || stored.extended.vwap<=0.0 ||
            stored.extended.sigma<stored.extended.tick_size) return false;
         int aliases[VG_EXTENDED_SLOTS]; ArrayInitialize(aliases,0);
         for(int slot=0;slot<VG_EXTENDED_SLOTS;slot++)
           {
            const int index=stored.extended.slot_index[slot];
            if(index < -1 || index>=stored.extended.count) return false;
            if(index>=0) aliases[index]|=1<<slot;
           }
         const double lower=stored.extended.vwap-stored.entry_deviation*stored.extended.sigma;
         const double upper=stored.extended.vwap+stored.entry_deviation*stored.extended.sigma;
         for(int i=0;i<stored.extended.count;i++)
           {
            if(!VGValidNumber(stored.extended.prices[i]) || stored.extended.prices[i]<=0.0 ||
               (i>0 && stored.extended.prices[i]<=stored.extended.prices[i-1]) ||
               stored.extended.prices[i]!=stored.plan.ladder.prices[i] || aliases[i]==0 ||
               aliases[i]!=stored.extended.alias_mask[i] || stored.extended.depth[i]<VG_NEAR || stored.extended.depth[i]>VG_FAR ||
               stored.extended.buy_zone[i]!=VGExtendedZone(VG_BUY,stored.extended.prices[i],stored.extended.vwap,lower,upper) ||
               stored.extended.sell_zone[i]!=VGExtendedZone(VG_SELL,stored.extended.prices[i],stored.extended.vwap,lower,upper)) return false;
           }
         const int eligible=VGExtendedEligibleMask(stored.extended,stored.plan.direction);
         for(int level=1;level<=stored.plan.depth;level++)
           {
            if(!VGLevelSelected(stored.plan,level)) continue;
            const int index=VGLevelIndex(stored.plan,level);
            if(index<0 || index>=stored.extended.count || (eligible&(1<<index))==0) return false;
           }
        }
      if(stored.requested_policy==RECOVERY_EFFICIENT)
        {
         if(stored.geometry_rule<RECOVERY_FIRST || stored.geometry_rule>COVERAGE_FIRST) return false;
         if(stored.phase!=VG_FLAT &&
            (stored.geometry_entry_cap<1 || stored.geometry_invalidation_offset<1 ||
             VGPlannedCount(stored.plan)>stored.geometry_entry_cap ||
             (int)stored.plan.direction*(VGLevelIndex(stored.plan,stored.plan.depth)-stored.plan.invalidation_index)!=
                stored.geometry_invalidation_offset)) return false;
         if(stored.planning_policy==RISK_NORMALIZED &&
            ((stored.geometry_fallback!=VG_GEOMETRY_VOLATILITY && stored.geometry_fallback!=VG_GEOMETRY_METRICS) ||
             stored.geometry_metrics_known ||
             (stored.geometry_fallback==VG_GEOMETRY_VOLATILITY && stored.volatility_ready) ||
             (stored.geometry_fallback==VG_GEOMETRY_METRICS && !stored.volatility_ready))) return false;
         if(stored.planning_policy==RECOVERY_EFFICIENT &&
            (!stored.volatility_ready || !VGValidNumber(stored.planning_sigma) || stored.planning_sigma<=0.0 ||
             !stored.geometry_metrics_known || stored.geometry_fallback!=VG_GEOMETRY_NONE ||
             stored.plan.selected_mask==0 || !VGValidNumber(stored.geometry_rbr) || stored.geometry_rbr<0.0 ||
             !VGValidNumber(stored.geometry_nrd) || stored.geometry_nrd<0.0 ||
             !VGValidNumber(stored.geometry_nsc) || stored.geometry_nsc<0.0 ||
             !VGValidNumber(stored.geometry_peak_lots) || stored.geometry_peak_lots<=0.0 ||
             (VGPlannedCount(stored.plan)==1 && stored.geometry_ase!=EMPTY_VALUE) ||
             (VGValidNumber(stored.geometry_ase) && stored.geometry_ase<0.0) ||
             (stored.geometry_rule==SPACING_FIRST && VGPlannedCount(stored.plan)>1 && !VGValidNumber(stored.geometry_ase)))) return false;
        }
      else if(stored.geometry_fallback!=VG_GEOMETRY_NONE) return false;
      if(stored.phase!=VG_FLAT)
        {
         if(stored.initial_risk_known && (!VGValidNumber(stored.initial_risk) || stored.initial_risk<0.0)) return false;
         if(stored.structural_max!=0 && (stored.structural_max<stored.plan.depth || stored.structural_max>(extended ? VG_MAX_PIVOTS : 7))) return false;
         if(stored.planning_policy!=LEGACY_PLAN)
           {
            double expected;
            if(!VGRiskBudget(stored.initiation_equity,stored.risk_percent,stored.original_cap,expected) ||
               stored.risk_budget!=expected || stored.loss_cap!=stored.risk_budget ||
               !stored.initial_risk_known || stored.initial_risk>stored.risk_budget ||
               stored.structural_max<stored.plan.depth) return false;
           }
         else if(stored.risk_budget!=0.0 || stored.risk_percent!=0.0 || stored.initiation_equity!=0.0 ||
                 stored.original_cap!=stored.loss_cap) return false;
        }
      if(stored.exit_policy!=STRUCTURAL && stored.exit_policy!=ADAPTIVE) return false;
      if(stored.exit_policy==ADAPTIVE && (!VGValidNumber(stored.profit_lock_percent) ||
         stored.profit_lock_percent<=0.0 || stored.profit_lock_percent>=100.0)) return false;
      if(stored.profit_active && (stored.exit_policy!=ADAPTIVE || !stored.trailing_armed ||
         stored.activation_ms<=0 || !VGValidNumber(stored.profit_peak) || stored.profit_peak<0.0 ||
         (stored.activation_route!=VG_ACT_MONEY && stored.activation_route!=VG_ACT_STRUCTURE) ||
         stored.phase==VG_FLAT || stored.pending_level!=0)) return false;
      if(!stored.profit_active && (stored.activation_route!=VG_ACT_NONE || stored.activation_ms!=0)) return false;
      if(stored.exit_policy==ADAPTIVE && stored.trailing_armed!=stored.profit_active) return false;
      if(stored.phase!=VG_FLAT &&
         (stored.plan.ladder.count<2 || stored.plan.ladder.count>(extended ? VG_MAX_PIVOTS : VG_LEGACY_MAX_PIVOTS) ||
          stored.plan.depth<1 || stored.plan.depth>(extended ? VG_MAX_PIVOTS : VG_LEGACY_MAX_PIVOTS) ||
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
         if(!VGValidGeometry(stored.plan) || stored.identity<=0 || stored.plan.depth>stored.plan.ladder.count ||
            stored.executed>stored.deepest || stored.reached<stored.deepest ||
            VGLevelIndex(stored.plan,stored.plan.depth)<0 ||
            VGLevelIndex(stored.plan,stored.plan.depth)>=stored.plan.ladder.count ||
            (int)stored.plan.direction*(VGLevelIndex(stored.plan,stored.plan.depth)-stored.plan.invalidation_index)<=0)
            return false;
         for(int i=0;i<stored.plan.ladder.count;i++)
            if(!VGValidNumber(stored.plan.ladder.prices[i]) ||
               (i>0 && stored.plan.ladder.prices[i]<=stored.plan.ladder.prices[i-1])) return false;
         if(stored.planning_policy!=RECOVERY_EFFICIENT && !extended && VGPlannedCount(stored.plan)!=stored.plan.depth) return false;
         if((stored.missed_mask&~VGPlanMask(stored.plan))!=0) return false;
         int mask=0,deepest=0;
         for(int i=0;i<stored.member_count;i++)
           {
            if(stored.ids[i]==0 || !VGLevelSelected(stored.plan,stored.levels[i]) ||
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
      if(stored.pending_level>0 && (!VGLevelSelected(stored.plan,stored.pending_level) || stored.pending_time<=0 || stored.pending_level<stored.deepest)) return false;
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

// Preserve the exact legacy layout; copy fields explicitly, not by assuming padding.
bool VGMigrateBasketV4(const VGBasketRecordV4 &old,VGBasketRecord &out)
  {
   if(!VGValidateBasketRecordV4(old)) return false;
   ZeroMemory(out);
   out.schema=8;
   out.profile=-1;
   out.phase=old.phase;
   out.identity=old.identity;
   VGUpgradePlan(old.plan,out.plan);
   out.executed=old.executed;
   out.deepest=old.deepest;
   out.reached=old.reached;
   out.member_count=old.member_count;
   out.filled_mask=old.filled_mask;
   out.fixed_tp_max=old.fixed_tp_max;
   out.recovery_offset=old.recovery_offset;
   out.trailing_offset=old.trailing_offset;
   out.macro_tf=old.macro_tf;
   out.pivot_tf=old.pivot_tf;
   out.micro_tf=old.micro_tf;
   out.regime_filter=old.regime_filter;
   out.loss_cap=old.loss_cap;
   out.base_lot=old.base_lot;
   out.planned_loss=old.planned_loss;
   out.planned_margin=old.planned_margin;
   out.peak_volume=old.peak_volume;
   out.peak_equity=old.peak_equity;
   out.drawdown=old.drawdown;
   out.lowest_margin=old.lowest_margin;
   out.minimum_net=old.minimum_net;
   out.maximum_net=old.maximum_net;
   out.missed_mask=old.missed_mask;
   out.freeze_count=old.freeze_count;
   out.metrics_started=old.metrics_started;
   out.net_metrics_started=old.net_metrics_started;
   out.pending_level=old.pending_level;
   out.pending_order=old.pending_order;
   out.pending_retcode=old.pending_retcode;
   out.pending_time=old.pending_time;
   out.pending_deal=old.pending_deal;
   out.close_ticket=old.close_ticket;
   out.close_order=old.close_order;
   out.close_volume=old.close_volume;
   out.close_identifier=old.close_identifier;
   out.close_time=old.close_time;
   out.close_tag=old.close_tag;
   out.close_retcode=old.close_retcode;
   out.trailing_armed=old.trailing_armed;
   out.trail_reached=old.trail_reached;
   out.trail_stop=old.trail_stop;
   out.sl_pending_ticket=old.sl_pending_ticket;
   out.sl_pending_stop=old.sl_pending_stop;
   for(int i=0;i<VG_MAX_MEMBERS;i++)
     {
      out.ids[i]=old.ids[i];
      out.volumes[i]=old.volumes[i];
      out.levels[i]=old.levels[i];
     }
   out.planning_policy=LEGACY_PLAN;
   out.original_cap=old.loss_cap;
   out.exit_policy=STRUCTURAL;
   out.profit_lock_percent=50.0;
   return VGValidateBasketRecord(out);
  }

bool VGMigrateBasketV5(const VGBasketRecordV5 &old,VGBasketRecord &out)
  {
   if(!VGValidateBasketRecordV5(old)) return false;
   ZeroMemory(out);
   out.schema=8;
   out.profile=-1;
   out.phase=old.phase;
   out.identity=old.identity;
   VGUpgradePlan(old.plan,out.plan);
   out.executed=old.executed;
   out.deepest=old.deepest;
   out.reached=old.reached;
   out.member_count=old.member_count;
   out.filled_mask=old.filled_mask;
   out.fixed_tp_max=old.fixed_tp_max;
   out.recovery_offset=old.recovery_offset;
   out.trailing_offset=old.trailing_offset;
   out.macro_tf=old.macro_tf;
   out.pivot_tf=old.pivot_tf;
   out.micro_tf=old.micro_tf;
   out.regime_filter=old.regime_filter;
   out.loss_cap=old.loss_cap;
   out.base_lot=old.base_lot;
   out.planned_loss=old.planned_loss;
   out.planned_margin=old.planned_margin;
   out.peak_volume=old.peak_volume;
   out.peak_equity=old.peak_equity;
   out.drawdown=old.drawdown;
   out.lowest_margin=old.lowest_margin;
   out.minimum_net=old.minimum_net;
   out.maximum_net=old.maximum_net;
   out.missed_mask=old.missed_mask;
   out.freeze_count=old.freeze_count;
   out.metrics_started=old.metrics_started;
   out.net_metrics_started=old.net_metrics_started;
   out.pending_level=old.pending_level;
   out.pending_order=old.pending_order;
   out.pending_retcode=old.pending_retcode;
   out.pending_time=old.pending_time;
   out.pending_deal=old.pending_deal;
   out.close_ticket=old.close_ticket;
   out.close_order=old.close_order;
   out.close_volume=old.close_volume;
   out.close_identifier=old.close_identifier;
   out.close_time=old.close_time;
   out.close_tag=old.close_tag;
   out.close_retcode=old.close_retcode;
   out.trailing_armed=old.trailing_armed;
   out.trail_reached=old.trail_reached;
   out.trail_stop=old.trail_stop;
   out.sl_pending_ticket=old.sl_pending_ticket;
   out.sl_pending_stop=old.sl_pending_stop;
   for(int i=0;i<VG_MAX_MEMBERS;i++)
     {
      out.ids[i]=old.ids[i];
      out.volumes[i]=old.volumes[i];
      out.levels[i]=old.levels[i];
     }
   out.planning_policy=LEGACY_PLAN;
   out.original_cap=old.loss_cap;
   out.exit_policy=old.exit_policy;
   out.profit_lock_percent=old.profit_lock_percent;
   out.profit_active=old.profit_active;
   out.activation_route=old.activation_route;
   out.activation_ms=old.activation_ms;
   out.profit_peak=old.profit_peak;
   return VGValidateBasketRecord(out);
  }

bool VGMigrateBasketV6(const VGBasketRecordV6 &old,VGBasketRecord &out)
  {
   if(!VGValidateBasketRecordV6(old)) return false;
   ZeroMemory(out);
   out.schema=8;
   out.profile=-1;
   out.phase=old.phase;
   out.identity=old.identity;
   VGUpgradePlan(old.plan,out.plan);
   out.executed=old.executed;
   out.deepest=old.deepest;
   out.reached=old.reached;
   out.member_count=old.member_count;
   out.filled_mask=old.filled_mask;
   out.fixed_tp_max=old.fixed_tp_max;
   out.recovery_offset=old.recovery_offset;
   out.trailing_offset=old.trailing_offset;
   out.macro_tf=old.macro_tf;
   out.pivot_tf=old.pivot_tf;
   out.micro_tf=old.micro_tf;
   out.regime_filter=old.regime_filter;
   out.loss_cap=old.loss_cap;
   out.base_lot=old.base_lot;
   out.planned_loss=old.planned_loss;
   out.planned_margin=old.planned_margin;
   out.peak_volume=old.peak_volume;
   out.peak_equity=old.peak_equity;
   out.drawdown=old.drawdown;
   out.lowest_margin=old.lowest_margin;
   out.minimum_net=old.minimum_net;
   out.maximum_net=old.maximum_net;
   out.missed_mask=old.missed_mask;
   out.freeze_count=old.freeze_count;
   out.metrics_started=old.metrics_started;
   out.net_metrics_started=old.net_metrics_started;
   out.pending_level=old.pending_level;
   out.pending_order=old.pending_order;
   out.pending_retcode=old.pending_retcode;
   out.pending_time=old.pending_time;
   out.pending_deal=old.pending_deal;
   out.close_ticket=old.close_ticket;
   out.close_order=old.close_order;
   out.close_volume=old.close_volume;
   out.close_identifier=old.close_identifier;
   out.close_time=old.close_time;
   out.close_tag=old.close_tag;
   out.close_retcode=old.close_retcode;
   out.trailing_armed=old.trailing_armed;
   out.trail_reached=old.trail_reached;
   out.trail_stop=old.trail_stop;
   out.sl_pending_ticket=old.sl_pending_ticket;
   out.sl_pending_stop=old.sl_pending_stop;
   for(int i=0;i<VG_MAX_MEMBERS;i++)
     {
      out.ids[i]=old.ids[i];
      out.volumes[i]=old.volumes[i];
      out.levels[i]=old.levels[i];
     }
   out.planning_policy=old.planning_policy;
   out.requested_policy=old.planning_policy;
   out.initiation_equity=old.initiation_equity;
   out.risk_percent=old.risk_percent;
   out.original_cap=old.original_cap;
   out.risk_budget=old.risk_budget;
   out.initial_risk=old.initial_risk;
   out.initial_risk_known=old.initial_risk_known;
   out.initial_cost_known=old.initial_cost_known;
   out.structural_max=old.structural_max;
   out.exit_policy=old.exit_policy;
   out.profit_lock_percent=old.profit_lock_percent;
   out.profit_active=old.profit_active;
   out.activation_route=old.activation_route;
   out.activation_ms=old.activation_ms;
   out.profit_peak=old.profit_peak;
   return VGValidateBasketRecord(out);
  }

bool VGMigrateBasketV7(const VGBasketRecordV7 &old,VGBasketRecord &out)
  {
   if(old.schema!=7 || old.planning_policy>RECOVERY_EFFICIENT || old.requested_policy>RECOVERY_EFFICIENT || old.plan.ladder.count<0 || old.plan.ladder.count>VG_LEGACY_MAX_PIVOTS) return false;
   ZeroMemory(out);
   out.schema=8;
   out.profile=-1;
   out.plan.ladder.period=old.plan.ladder.period;
   out.plan.ladder.source=old.plan.ladder.source;
   out.plan.ladder.count=old.plan.ladder.count;
   for(int i=0;i<VG_LEGACY_MAX_PIVOTS;i++) out.plan.ladder.prices[i]=old.plan.ladder.prices[i];
   out.plan.direction=old.plan.direction;
   out.plan.start=old.plan.start;
   out.plan.depth=old.plan.depth;
   out.plan.invalidation_index=old.plan.invalidation_index;
   out.plan.selected_mask=old.plan.selected_mask;
   out.phase=old.phase;
   out.identity=old.identity;
   out.executed=old.executed;
   out.deepest=old.deepest;
   out.reached=old.reached;
   out.member_count=old.member_count;
   for(int i=0;i<VG_MAX_MEMBERS;i++) out.ids[i]=old.ids[i];
   for(int i=0;i<VG_MAX_MEMBERS;i++) out.volumes[i]=old.volumes[i];
   for(int i=0;i<VG_MAX_MEMBERS;i++) out.levels[i]=old.levels[i];
   out.filled_mask=old.filled_mask;
   out.fixed_tp_max=old.fixed_tp_max;
   out.recovery_offset=old.recovery_offset;
   out.trailing_offset=old.trailing_offset;
   out.macro_tf=old.macro_tf;
   out.pivot_tf=old.pivot_tf;
   out.micro_tf=old.micro_tf;
   out.regime_filter=old.regime_filter;
   out.loss_cap=old.loss_cap;
   out.base_lot=old.base_lot;
   out.planned_loss=old.planned_loss;
   out.planned_margin=old.planned_margin;
   out.peak_volume=old.peak_volume;
   out.peak_equity=old.peak_equity;
   out.drawdown=old.drawdown;
   out.lowest_margin=old.lowest_margin;
   out.minimum_net=old.minimum_net;
   out.maximum_net=old.maximum_net;
   out.missed_mask=old.missed_mask;
   out.freeze_count=old.freeze_count;
   out.metrics_started=old.metrics_started;
   out.net_metrics_started=old.net_metrics_started;
   out.pending_level=old.pending_level;
   out.pending_order=old.pending_order;
   out.pending_retcode=old.pending_retcode;
   out.pending_time=old.pending_time;
   out.pending_deal=old.pending_deal;
   out.close_ticket=old.close_ticket;
   out.close_order=old.close_order;
   out.close_volume=old.close_volume;
   out.close_identifier=old.close_identifier;
   out.close_time=old.close_time;
   out.close_tag=old.close_tag;
   out.close_retcode=old.close_retcode;
   out.trailing_armed=old.trailing_armed;
   out.trail_reached=old.trail_reached;
   out.trail_stop=old.trail_stop;
   out.sl_pending_ticket=old.sl_pending_ticket;
   out.sl_pending_stop=old.sl_pending_stop;
   out.exit_policy=old.exit_policy;
   out.profit_lock_percent=old.profit_lock_percent;
   out.profit_active=old.profit_active;
   out.activation_route=old.activation_route;
   out.activation_ms=old.activation_ms;
   out.profit_peak=old.profit_peak;
   out.planning_policy=old.planning_policy;
   out.initiation_equity=old.initiation_equity;
   out.risk_percent=old.risk_percent;
   out.original_cap=old.original_cap;
   out.risk_budget=old.risk_budget;
   out.initial_risk=old.initial_risk;
   out.initial_risk_known=old.initial_risk_known;
   out.initial_cost_known=old.initial_cost_known;
   out.structural_max=old.structural_max;
   out.requested_policy=old.requested_policy;
   out.geometry_rule=old.geometry_rule;
   out.geometry_fallback=old.geometry_fallback;
   out.prefer_multi_entry=old.prefer_multi_entry;
   out.volatility_ready=old.volatility_ready;
   out.geometry_metrics_known=old.geometry_metrics_known;
   out.geometry_entry_cap=old.geometry_entry_cap;
   out.geometry_invalidation_offset=old.geometry_invalidation_offset;
   out.planning_sigma=old.planning_sigma;
   out.geometry_rbr=old.geometry_rbr;
   out.geometry_nrd=old.geometry_nrd;
   out.geometry_nsc=old.geometry_nsc;
   out.geometry_ase=old.geometry_ase;
   out.geometry_peak_lots=old.geometry_peak_lots;
   return VGValidateBasketRecord(out);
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
