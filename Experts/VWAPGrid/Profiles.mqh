#ifndef VWAP_GRID_PROFILES_MQH
#define VWAP_GRID_PROFILES_MQH
#include "State.mqh"

// Resolve the selected preset and independent overrides without chart state.
bool VGResolveTimeframes(const VG_TIMEFRAME_PROFILE profile,
                         const bool override_macro,const bool override_pivot,const bool override_micro,
                         const ENUM_TIMEFRAMES macro,const ENUM_TIMEFRAMES pivot,const ENUM_TIMEFRAMES micro,
                         VGConfig &out)
  {
   if(profile!=INTRADAY && profile!=SCALPER) return false;
   const ENUM_TIMEFRAMES m=override_macro ? macro : (profile==INTRADAY ? PERIOD_D1 : PERIOD_H8);
   const ENUM_TIMEFRAMES p=override_pivot ? pivot : (profile==INTRADAY ? PERIOD_H4 : PERIOD_H1);
   const ENUM_TIMEFRAMES s=override_micro ? micro : (profile==INTRADAY ? PERIOD_M15 : PERIOD_M3);
   if(!VGAligned(s,p) || !VGAligned(p,m)) return false;
   out.macro_tf=m; out.pivot_tf=p; out.micro_tf=s;
   out.profile=profile;
   out.custom_profile=override_macro || override_pivot || override_micro;
   return true;
  }
#endif
