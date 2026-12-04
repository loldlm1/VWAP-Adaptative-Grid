#ifndef VWAP_GRID_PROFILES_MQH
#define VWAP_GRID_PROFILES_MQH
#include "State.mqh"

enum VG_TIMEFRAME_PROFILE { INTRADAY=0, SCALPER=1 };

// T01 RED checkpoint: extract the existing explicit-timeframe behavior.
// Profile resolution is deliberately not implemented until the native RED is observed.
bool VGResolveTimeframes(const VG_TIMEFRAME_PROFILE profile,
                         const bool override_macro,const bool override_pivot,const bool override_micro,
                         const ENUM_TIMEFRAMES macro,const ENUM_TIMEFRAMES pivot,const ENUM_TIMEFRAMES micro,
                         VGConfig &out)
  {
   out.macro_tf=macro;
   out.pivot_tf=pivot;
   out.micro_tf=micro;
   return VGAligned(out.micro_tf,out.pivot_tf) && VGAligned(out.pivot_tf,out.macro_tf);
  }
#endif
