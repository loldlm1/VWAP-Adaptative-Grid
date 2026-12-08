#ifndef VWAP_GRID_OPPORTUNITY_RESEARCH_MQH
#define VWAP_GRID_OPPORTUNITY_RESEARCH_MQH
#include "Research.mqh"
#include "MarketRegime.mqh"
#include "ExtendedPlanning.mqh"

// A run-local opportunity joins the incumbent planning/selection events to
// the basket identity. This is a predecision snapshot, never a trading input.
string VGROpportunityContext(const long id,const VGConfig &config,const MqlTick &tick,
                             const VGEntrySignal &signal,const VGVWAPSnapshot &macro,
                             const VGVWAPSnapshot &micro,const datetime last_closed_m1,
                             const VGRegimeDecision &regime,const VGExtendedLadder &ladder,
                             const VGPlanningContext &planning,const VG_COST_QUALITY quality,
                             const bool ready,const bool planning_ready,const double budget,const double ceiling)
  {
   const bool sigma=micro.valid && VGValidNumber(micro.sigma) && micro.sigma>0.0;
   const bool micro_known=micro.valid && VGValidNumber(micro.value);
   const bool macro_known=macro.valid && VGValidNumber(macro.value);
   const double mid=tick.bid+(tick.ask-tick.bid)*0.5;
   const double bandwidth=(micro_known && sigma && micro.value!=0.0 ? 2.0*micro.sigma/MathAbs(micro.value) : EMPTY_VALUE);
   return StringFormat("opportunity=%I64d;direction=%d;quote=%s;pivot=%s;previous_quote=%s;bid=%s;ask=%s;initial_index=%d;eligible_mask=%d;blocked_mask=%d",
                       id,(int)signal.direction,VGRNum(signal.quote),VGRNum(signal.pivot),VGRNum(signal.previous_quote),
                       VGRNum(tick.bid),VGRNum(tick.ask),signal.pivot_index,signal.eligible_mask,signal.blocked_mask)+
          StringFormat(";profile=%s;macro_anchor=%I64d;micro_anchor=%I64d;m1_closed=%I64d;macro_observations=%d;micro_observations=%d;pivot_period=%I64d;pivot_source=%I64d",
                       EnumToString(config.profile),(long)macro.anchor,(long)micro.anchor,(long)last_closed_m1,
                       macro.observations,micro.observations,(long)ladder.period,(long)ladder.source)+
          StringFormat(";macro=%s;micro=%s;sigma=%s;macro_sigma_distance=%s;pivot_sigma_distance=%s;bandwidth=%s;spread=%s;ready=%d",
                       VGRNum(macro_known ? macro.value : EMPTY_VALUE),VGRNum(micro_known ? micro.value : EMPTY_VALUE),
                       VGRNum(micro.valid ? micro.sigma : EMPTY_VALUE),VGRNum(macro_known && sigma ? (mid-macro.value)/micro.sigma : EMPTY_VALUE),
                       VGRNum(micro_known && sigma ? (signal.pivot-micro.value)/micro.sigma : EMPTY_VALUE),
                       VGRNum(bandwidth),VGRNum(tick.ask-tick.bid),(int)ready)+
          StringFormat(";regime_known=%d;frozen=%d;regime_bar=%I64d;regime_seconds=%d;ker=%s;expansion=%s;p80=%s;samples=%d",
                       (int)regime.known,(int)regime.frozen,(long)(regime.known ? regime.observed_bar : 0),PeriodSeconds(config.micro_tf),
                       VGRNum(regime.known ? regime.adverse_ker : EMPTY_VALUE),VGRNum(regime.known ? regime.expansion : EMPTY_VALUE),
                       VGRNum(regime.known ? regime.p80 : EMPTY_VALUE),regime.known ? regime.samples : 0)+
          StringFormat(";cost_quality=%s;cost_usable=%d;cost_bootstrap=%d;ledger_known=%d;entry_cost=%s;exit_cost=%s;free_margin=%s;account_volume=%s;budget=%s;ceiling=%s;planning_ready=%d",
                       EnumToString(quality),(int)planning.costs_known,(int)planning.cost_bootstrap,(int)planning.ledger_known,
                       VGRNum(planning.costs_known ? planning.entry_cost : EMPTY_VALUE),VGRNum(planning.costs_known ? planning.cost : EMPTY_VALUE),
                       VGRNum(planning.free_margin),VGRNum(planning.account_volume),VGRNum(budget>0.0 ? budget : EMPTY_VALUE),
                       VGRNum(ceiling>0.0 ? ceiling : EMPTY_VALUE),(int)planning_ready);
  }
#endif
