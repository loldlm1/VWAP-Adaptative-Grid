#ifndef VWAP_GRID_STATE_MQH
#define VWAP_GRID_STATE_MQH

enum VG_PIVOT_TYPE
  {
   Classic=0,
   Fibonacci=1,
   Camarilla=2
  };
enum VG_ENTRY_MODE
  {
   VWAP=0,
   BANDS=1
  };
enum VG_DIRECTION
  {
   VG_SELL=-1,
   VG_NEUTRAL=0,
   VG_BUY=1
  };

bool VGValidNumber(const double value)
  {
   return MathIsValidNumber(value) && value!=EMPTY_VALUE;
  }

bool VGValidQuote(const double bid,const double ask)
  {
   return VGValidNumber(bid) && VGValidNumber(ask) &&
          bid<=ask && (bid!=0.0 || ask!=0.0);
  }

// Match the original VWAP's broker-calendar anchors, not the chart period.
datetime VGAnchor(const datetime time,const ENUM_TIMEFRAMES period)
  {
   if(time<=0 || period==PERIOD_CURRENT) return 0;
   if(period==PERIOD_MN1)
     {
      MqlDateTime parts;
      if(!TimeToStruct(time,parts)) return 0;
      parts.day=1;
      parts.hour=0;
      parts.min=0;
      parts.sec=0;
      return StructToTime(parts);
     }
   if(period==PERIOD_W1)
     {
      const long offset=4*86400;
      return (datetime)((((long)time+offset)/604800)*604800-offset);
     }
   const int seconds=PeriodSeconds(period);
   return seconds>0 ? (datetime)(((long)time/seconds)*seconds) : 0;
  }

bool VGAligned(const ENUM_TIMEFRAMES inner,const ENUM_TIMEFRAMES outer)
  {
   if(inner==PERIOD_CURRENT || outer==PERIOD_CURRENT) return false;
   const int a=PeriodSeconds(inner),b=PeriodSeconds(outer);
   if(a<=0 || b<=a) return false;
   if(outer==PERIOD_MN1)
      return a<=86400 && 86400%a==0; // Weeks can straddle a month.
   if(outer==PERIOD_W1)
      return a<=86400 && 86400%a==0;
   return b%a==0 && 86400%b==0;
  }

enum VG_PLANNING_POLICY { LEGACY_PLAN=0, RISK_NORMALIZED=1, RECOVERY_EFFICIENT=2, ADAPTIVE_17=3 };
enum VG_TIMEFRAME_PROFILE { INTRADAY=0, SCALPER=1 };
enum VG_GEOMETRY_RULE { RECOVERY_FIRST=0, SPACING_FIRST=1, COVERAGE_FIRST=2 };
enum VG_GEOMETRY_FALLBACK { VG_GEOMETRY_NONE=0, VG_GEOMETRY_VOLATILITY=1, VG_GEOMETRY_METRICS=2 };

bool VGNormalizedPolicy(const VG_PLANNING_POLICY policy)
  {
   return policy==RISK_NORMALIZED || policy==RECOVERY_EFFICIENT || policy==ADAPTIVE_17;
  }

bool VGRiskBudget(const double equity,const double percent,const double absolute_cap,double &budget)
  {
   budget=EMPTY_VALUE;
   if(!VGValidNumber(equity) || equity<=0.0 || !VGValidNumber(percent) ||
      percent<=0.0 || percent>=100.0 || !VGValidNumber(absolute_cap) || absolute_cap<0.0) return false;
   const double raw=equity*(percent/100.0);
   if(!VGValidNumber(raw) || raw<=0.0) return false;
   budget=(absolute_cap>0.0 ? MathMin(raw,absolute_cap) : raw);
   return true;
  }

enum VG_EXIT_POLICY { STRUCTURAL=0, ADAPTIVE=1 };
enum VG_ACTIVATION_ROUTE { VG_ACT_NONE=0, VG_ACT_MONEY=1, VG_ACT_STRUCTURE=2 };

struct VGConfig
  {
   ENUM_TIMEFRAMES macro_tf;
   ENUM_TIMEFRAMES pivot_tf;
   ENUM_TIMEFRAMES micro_tf;
   VG_PIVOT_TYPE   pivot_type;
   VG_ENTRY_MODE   entry_mode;
   double          deviation;
   double          initial_lot;
   int             max_levels;
   int             fixed_tp_max;
   int             recovery_offset;
   int             trailing_offset;
   int             invalidation_offset;
   bool            regime_filter;
   double          loss_cap;
   ulong           magic;
   bool            show_visuals;
   VG_EXIT_POLICY  exit_policy;
   double          profit_lock_percent;
   VG_PLANNING_POLICY planning_policy;
   double          grid_risk_percent;
   VG_GEOMETRY_RULE geometry_rule;
   bool            prefer_multi_entry;
   VG_TIMEFRAME_PROFILE profile;
   bool            custom_profile;
   int             max_grid_entries;
   double          account_risk_percent;
  };

bool VGValidateConfig(const VGConfig &c,string &reason)
  {
   reason="";
   if(!VGAligned(c.micro_tf,c.pivot_tf) || !VGAligned(c.pivot_tf,c.macro_tf))
      reason="Incompatible timeframe anchors";
   else if(c.pivot_type!=Classic && c.pivot_type!=Fibonacci && c.pivot_type!=Camarilla)
      reason="Invalid pivot type";
   else if(c.entry_mode!=VWAP && c.entry_mode!=BANDS)
      reason="Invalid entry mode";
   else if(!VGValidNumber(c.deviation) || c.deviation<=0.0)
      reason="Standard_Deviation must be positive";
   else if(!VGValidNumber(c.initial_lot) || c.initial_lot<0.0)
      reason="Initial_Lot must be nonnegative";
   else if(c.recovery_offset<1 || c.invalidation_offset<1 ||
           (c.planning_policy!=ADAPTIVE_17 && (c.max_levels<1 || c.fixed_tp_max<0 || c.trailing_offset<1)))
      reason="Invalid depth or offsets";
   else if(!VGValidNumber(c.loss_cap) || c.loss_cap<0.0 || c.magic==0)
      reason="Invalid loss cap or Magic_Number";
   else if(c.exit_policy!=STRUCTURAL && c.exit_policy!=ADAPTIVE)
      reason="Invalid Exit_Policy";
   else if(c.exit_policy==ADAPTIVE && (!VGValidNumber(c.profit_lock_percent) ||
           c.profit_lock_percent<=0.0 || c.profit_lock_percent>=100.0))
      reason="Profit_Lock_Percent must be strictly between 0 and 100";
   else if(!VGValidNumber(c.account_risk_percent) || c.account_risk_percent<=0.0 || c.account_risk_percent>=100.0)
      reason="Account_Risk_Percent must be strictly between 0 and 100";
   else if(c.planning_policy==ADAPTIVE_17 &&
           (c.pivot_type!=Camarilla || c.exit_policy!=ADAPTIVE ||
            c.max_grid_entries<1 || c.max_grid_entries>8 || c.recovery_offset>16 || c.invalidation_offset>16 ||
            !VGValidNumber(c.grid_risk_percent) || c.grid_risk_percent<=0.0 || c.grid_risk_percent>=100.0))
      reason="Invalid ADAPTIVE_17 configuration";
   else if(c.planning_policy!=LEGACY_PLAN && c.planning_policy!=ADAPTIVE_17 && !VGNormalizedPolicy(c.planning_policy))
      reason="Invalid Planning_Policy";
   else if(VGNormalizedPolicy(c.planning_policy) && (!VGValidNumber(c.grid_risk_percent) ||
           c.grid_risk_percent<=0.0 || c.grid_risk_percent>=100.0))
      reason="Grid_Risk_Percent must be strictly between 0 and 100";
   else if(c.planning_policy==RECOVERY_EFFICIENT && (c.geometry_rule<RECOVERY_FIRST || c.geometry_rule>COVERAGE_FIRST))
      reason="Invalid Geometry_Selection_Rule";
   return reason=="";
  }

#endif
