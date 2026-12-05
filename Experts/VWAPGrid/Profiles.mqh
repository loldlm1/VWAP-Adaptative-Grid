#ifndef VWAP_GRID_PROFILES_MQH
#define VWAP_GRID_PROFILES_MQH
#include "State.mqh"

// Resolve the public profile and policy. Historical enums and stored basket
// configuration remain internal; no chart period or user TF override is used.
bool VGResolvePublicConfig(const VG_TIMEFRAME_PROFILE profile,
                           const VG_PLANNING_POLICY policy,VGConfig &out)
  {
   if(profile!=INTRADAY && profile!=SCALPER) return false;
   if(policy!=LEGACY_PLAN && policy!=RISK_NORMALIZED && policy!=RECOVERY_EFFICIENT && policy!=ADAPTIVE_17)
      return false;
   out.macro_tf=(profile==INTRADAY ? PERIOD_D1 : PERIOD_H8);
   out.pivot_tf=(profile==INTRADAY ? PERIOD_H4 : PERIOD_H1);
   out.micro_tf=(profile==INTRADAY ? PERIOD_M15 : PERIOD_M3);
   out.profile=profile;
   out.custom_profile=false;
   out.planning_policy=policy;
   out.pivot_type=Camarilla;
   out.entry_mode=BANDS;
   out.max_levels=6;
   out.fixed_tp_max=2;
   out.trailing_offset=1;
   out.regime_filter=true;
   out.exit_policy=(policy==ADAPTIVE_17 ? ADAPTIVE : STRUCTURAL);
   out.geometry_rule=COVERAGE_FIRST;
   out.prefer_multi_entry=true;
   // These public controls have no meaning for a new legacy basket.
   if(policy!=ADAPTIVE_17)
     {
      out.max_grid_entries=8;
      out.profit_lock_percent=50.0;
     }
   return VGAligned(out.micro_tf,out.pivot_tf) && VGAligned(out.pivot_tf,out.macro_tf);
  }
#endif
