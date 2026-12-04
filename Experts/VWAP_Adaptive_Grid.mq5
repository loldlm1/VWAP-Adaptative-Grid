#property version "1.050"
#property description "VWAP Adaptive Grid v0.5.0 - provisional integration"
#include "VWAPGrid\MarketData.mqh"
#include "VWAPGrid\Signals.mqh"
#include "VWAPGrid\BasketEngine.mqh"
#include "VWAPGrid\MarketRegime.mqh"
#include "VWAPGrid\Dashboard.mqh"
#include "VWAPGrid\Profiles.mqh"

input VG_TIMEFRAME_PROFILE Timeframe_Profile=INTRADAY;
input bool Use_Macro_Timeframe_Override=false;
input bool Use_Pivot_Timeframe_Override=false;
input bool Use_Micro_Timeframe_Override=false;
input ENUM_TIMEFRAMES Macro_Timeframe=PERIOD_D1;
input ENUM_TIMEFRAMES Pivot_Timeframe=PERIOD_H1;
input ENUM_TIMEFRAMES Micro_Timeframe=PERIOD_M3;
input VG_PIVOT_TYPE Pivot_Type=Camarilla;
input VG_ENTRY_MODE Entry_Mode=BANDS;
input double Standard_Deviation=2.0;
input double Initial_Lot=0.0;
input int Grid_Max_Levels=6;
input int Fixed_TP_Max_Level=2;
input int Recovery_Offset_Levels=2;
input int Trailing_Offset_Levels=1;
input int Invalidation_Offset_Levels=1;
input bool Market_Regime_Filter=true;
input double Max_Grid_Loss_Money=0.0;
input ulong Magic_Number=26112801;
input bool Show_Visuals=true;
input bool Research_Debug=false;
input VG_EXIT_POLICY Exit_Policy=STRUCTURAL;
input double Profit_Lock_Percent=50.0;
input VG_PLANNING_POLICY Planning_Policy=LEGACY_PLAN;
input double Grid_Risk_Percent=2.0;
input int Max_Grid_Entries=8;
input double Account_Risk_Percent=4.0;

VGConfig g_config;
CVGMarketData g_market;
CVGEntrySignals g_signals;
CVGExtendedSignals g_extended_signals;
VGExtendedLadder g_extended_ladder;
CVGBasketEngine g_basket;
CVGMarketRegime g_regime;
string g_last_status="";
CVGDashboard g_dashboard;
datetime g_research_minute=0;
VGPivotLadder g_research_ladder;
double g_research_bid=0.0,g_research_ask=0.0;
bool g_research_baseline=false;
string g_research_regime="";


int OnInit()
  {
   if(!VGResolveTimeframes(Timeframe_Profile,Use_Macro_Timeframe_Override,Use_Pivot_Timeframe_Override,
                           Use_Micro_Timeframe_Override,Macro_Timeframe,Pivot_Timeframe,Micro_Timeframe,g_config))
     {
      Print("VWAP Grid: Incompatible timeframe anchors");
      return INIT_PARAMETERS_INCORRECT;
     }
   g_config.pivot_type=Pivot_Type;
   g_config.entry_mode=Entry_Mode;
   g_config.deviation=Standard_Deviation;
   g_config.initial_lot=Initial_Lot;
   g_config.max_levels=Grid_Max_Levels;
   g_config.fixed_tp_max=Fixed_TP_Max_Level;
   g_config.recovery_offset=Recovery_Offset_Levels;
   g_config.trailing_offset=Trailing_Offset_Levels;
   g_config.invalidation_offset=Invalidation_Offset_Levels;
   g_config.regime_filter=(Planning_Policy==ADAPTIVE_17 || Market_Regime_Filter);
   g_config.loss_cap=Max_Grid_Loss_Money;
   g_config.magic=Magic_Number;
   g_config.show_visuals=Show_Visuals;
   g_config.exit_policy=Exit_Policy;
   g_config.profit_lock_percent=Profit_Lock_Percent;
   g_config.planning_policy=Planning_Policy;
   g_config.grid_risk_percent=Grid_Risk_Percent;
   g_config.max_grid_entries=Max_Grid_Entries;
   g_config.account_risk_percent=Account_Risk_Percent;
   // Fixed operational hypothesis; alternative rules remain research-only.
   g_config.geometry_rule=COVERAGE_FIRST;
   g_config.prefer_multi_entry=true;
   string reason;
   if(!VGValidateConfig(g_config,reason))
     {
      Print("VWAP Grid: ",reason);
      return INIT_PARAMETERS_INCORRECT;
     }
   // Integration safety gate: never route an unfinished policy to legacy order submission.
   if(Planning_Policy==ADAPTIVE_17)
     { Print("VWAP Grid: ADAPTIVE_17 integration incomplete"); return INIT_PARAMETERS_INCORRECT; }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("VWAP Grid: hedging account required");
      return INIT_FAILED;
     }
   g_market.Reset();
   g_regime.Init(g_config);
   g_signals.Reset();
   g_extended_signals.Reset(); ZeroMemory(g_extended_ladder);
   g_last_status="";
   g_research_minute=0; g_research_baseline=false; g_research_regime="";
   VGClearLadder(g_research_ladder);
   if(!g_basket.Init(_Symbol,g_config)) return INIT_FAILED;
   vg_research.Init(Research_Debug,_Symbol,g_config);
   g_dashboard.Init(Show_Visuals && !MQLInfoInteger(MQL_OPTIMIZATION) &&
                    (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE)),Magic_Number);
   Print("VWAP Adaptive Grid v0.5.0 provisional integration; native QA pending.");
   return INIT_SUCCEEDED;
  }

void RenderDashboard(const MqlTick &tick,const VGVWAPSnapshot &macro,
                     const VGVWAPSnapshot &micro,const VGPivotLadder &ladder,
                     const string signal_status)
  {
   if(!g_dashboard.Due(tick.time)) return;
   VGBasketView basket;
   g_basket.View(basket);
   const double midpoint=tick.bid+(tick.ask-tick.bid)*0.5;
   const VG_DIRECTION direction=(macro.valid ?
      (midpoint>macro.value ? VG_BUY : (midpoint<macro.value ? VG_SELL : VG_NEUTRAL)) : VG_NEUTRAL);
   const VG_DIRECTION relevant=basket.active ? basket.plan.direction : direction;
   VGRegimeDecision regime;
   g_regime.Snapshot(relevant,regime);
   g_dashboard.Render(tick.time,macro,micro,ladder,basket,direction,regime,
                      g_regime.State(relevant),Standard_Deviation,signal_status);
  }

void ResearchExtendedLadder(const long id,const string role,const VGExtendedLadder &ladder)
  {
   if(!vg_research.Enabled()) return;
   vg_research.Event("LADDER_SNAPSHOT",id,0,"role="+role+";anchor="+IntegerToString((long)ladder.period)+
      ";source="+IntegerToString((long)ladder.source)+";unique="+IntegerToString(ladder.count)+
      ";classified="+IntegerToString((int)ladder.classified)+";pivot_vwap="+VGRNum(ladder.vwap)+";sigma="+VGRNum(ladder.sigma));
   for(int slot=0;slot<VG_EXTENDED_SLOTS;slot++)
     {
      const int i=ladder.slot_index[slot];
      const bool valid=i>=0 && i<ladder.count;
      vg_research.Event("LADDER_LEVEL",id,slot,"role="+role+";label="+VGExtendedLabel(slot)+
         ";index="+IntegerToString(valid ? i : -1)+";price="+VGRNum(valid ? ladder.prices[i] : EMPTY_VALUE)+
         ";class="+(valid ? EnumToString(ladder.depth[i]) : "NA")+
         ";buy_zone="+(valid ? EnumToString(ladder.buy_zone[i]) : "NA")+
         ";sell_zone="+(valid ? EnumToString(ladder.sell_zone[i]) : "NA"));
     }
  }

void ResearchMarket(const MqlTick &tick,const VGVWAPSnapshot &macro,
                    const VGVWAPSnapshot &micro,const VGPivotLadder &ladder,const bool flat)
  {
   if(!vg_research.Enabled()) return;
   const long id=g_basket.ResearchId();
   const datetime minute=VGAnchor(tick.time,PERIOD_M1);
   const string regimes=g_regime.State(VG_BUY)+"/"+g_regime.State(VG_SELL);
   const bool same=VGSameLadder(ladder,g_research_ladder);
   if(minute!=g_research_minute || regimes!=g_research_regime || !same)
     {
      VGBasketView view;
      g_basket.View(view);
      if(Planning_Policy==ADAPTIVE_17)
        {
         ResearchExtendedLadder(id,"current",g_extended_ladder);
         if(view.active) ResearchExtendedLadder(id,"frozen",view.extended);
         vg_research.Event("RISK_CONTEXT",id,0,"reserve="+VGRNum(view.reserved_risk)+
            ";ceiling="+VGRNum(view.strategy_ceiling)+";add_control="+view.add_control);
        }
      string levels="",frozen="";
      for(int i=0;i<ladder.count;i++) levels+=(i==0 ? "" : "|")+VGRNum(ladder.prices[i]);
      if(view.active)
         for(int i=0;i<view.plan.ladder.count;i++) frozen+=(i==0 ? "" : "|")+VGRNum(view.plan.ladder.prices[i]);
      vg_research.Event("MARKET",id,0,
         "macro="+VGRNum(macro.valid ? macro.value : EMPTY_VALUE)+";micro="+VGRNum(micro.valid ? micro.value : EMPTY_VALUE)+
         ";sigma="+VGRNum(micro.valid ? micro.sigma : EMPTY_VALUE)+
         ";upper="+VGRNum(micro.valid ? micro.value+Standard_Deviation*micro.sigma : EMPTY_VALUE)+
         ";lower="+VGRNum(micro.valid ? micro.value-Standard_Deviation*micro.sigma : EMPTY_VALUE)+
         ";spread="+VGRNum(tick.ask-tick.bid)+";ladder="+levels+";frozen="+frozen+
         ";planned="+IntegerToString(view.active ? view.plan.depth : 0)+";reached="+IntegerToString(view.depth)+
         ";filled="+IntegerToString(view.executed)+";deepest="+IntegerToString(view.deepest)+
         ";filled_mask="+IntegerToString(view.filled_mask)+";missed_mask="+IntegerToString(view.missed_mask)+
         ";be="+VGRNum(view.be)+";tp="+VGRNum(view.tp)+";trail="+VGRNum(view.trail)+
         ";invalidation="+VGRNum(view.invalidation)+";net="+VGRNum(view.net_known ? view.net : EMPTY_VALUE)+
         ";loss="+VGRNum(view.planned_loss)+";margin="+VGRNum(view.planned_margin)+
         ";cost_known="+IntegerToString((int)view.cost_known));
      for(int side=-1;side<=1;side+=2)
        {
         VGRegimeDecision r;
         g_regime.Snapshot((VG_DIRECTION)side,r);
         vg_research.Event("REGIME",id,0,
            StringFormat("direction=%d;state=%s;ker=%s;expansion=%s;p80=%s;samples=%d;normal_count=%d",
            side,g_regime.State((VG_DIRECTION)side),VGRNum(r.known ? r.adverse_ker : EMPTY_VALUE),
            VGRNum(r.known ? r.expansion : EMPTY_VALUE),VGRNum(r.known ? r.p80 : EMPTY_VALUE),r.samples,r.normal_count));
        }
      if(minute!=g_research_minute)
        {
         // Last fully closed source minute only; do not request future bars.
         MqlRates bars[1];
         if(CopyRates(_Symbol,PERIOD_M1,1,1,bars)==1 && bars[0].time+60<=minute)
            vg_research.Event("M1",id,0,StringFormat("bar_time=%I64d;open=%s;high=%s;low=%s;close=%s;tick_volume=%I64d",
                (long)bars[0].time,VGRNum(bars[0].open),VGRNum(bars[0].high),VGRNum(bars[0].low),VGRNum(bars[0].close),bars[0].tick_volume));
         else vg_research.Event("M1_MISSING",id,0,"");
        }
     }
   if(g_research_baseline && same && ladder.count>0)
     {
      const double midpoint=tick.bid+(tick.ask-tick.bid)*0.5;
      for(int i=0;i<ladder.count;i++)
        {
         const double p=ladder.prices[i];
         const bool buy=g_research_ask>p && tick.ask<=p;
         const bool sell=g_research_bid<p && tick.bid>=p;
         if(!buy && !sell) continue;
         const VG_DIRECTION dir=buy ? VG_BUY : VG_SELL;
         const double limit=micro.value+(Entry_Mode==BANDS ? -(double)dir*Standard_Deviation*micro.sigma : 0.0);
         const bool macro_ok=macro.valid && (dir==VG_BUY ? midpoint>macro.value : midpoint<macro.value);
         const bool micro_ok=(Planning_Policy==ADAPTIVE_17 ?
            (VGExtendedEligibleMask(g_extended_ladder,dir)&(1<<i))!=0 :
            (micro.valid && (dir==VG_BUY ? p<limit : p>limit)));
         vg_research.Event("INITIAL_CROSS",id,0,
             StringFormat("direction=%d;pivot=%s;index=%d;can_start=%d;macro_ok=%d;micro_ok=%d;regime_allowed=%d",
             (int)dir,VGRNum(p),i,(int)flat,(int)macro_ok,(int)micro_ok,(int)g_regime.Allowed(dir)));
        }
     }
   g_research_baseline=true; g_research_bid=tick.bid; g_research_ask=tick.ask;
   g_research_ladder=ladder; g_research_minute=minute; g_research_regime=regimes;
  }

void OnTick()
  {
   MqlTick tick;
   VGVWAPSnapshot macro,micro;
   VGPivotLadder ladder;
   VGEntrySignal signal;
   if(!SymbolInfoTick(_Symbol,tick) || !VGValidQuote(tick.bid,tick.ask))
     { g_signals.Reset(); g_extended_signals.Reset(); g_basket.PauseAdds(); return; }
   vg_research.Tick(tick);
   const bool can_start=g_basket.Manage(tick);
   g_regime.Refresh(_Symbol,tick.time);
   g_basket.ObserveRegime(g_regime.State(g_basket.Direction())=="FREEZE");
   ZeroMemory(macro); ZeroMemory(micro); ZeroMemory(ladder);
   if(!g_market.Refresh(_Symbol,g_config,tick.time,macro,micro,ladder))
     {
      g_signals.Reset(); g_extended_signals.Reset(); ZeroMemory(g_extended_ladder);
      g_basket.ResearchCrossings(tick,macro,g_regime.Allowed(g_basket.Direction()));
      if(Planning_Policy!=ADAPTIVE_17 && !can_start && macro.valid)
         g_basket.ConsiderAddition(tick,macro,g_regime.Allowed(g_basket.Direction()));
      else g_basket.PauseAdds();
      if(g_last_status!="MARKET DATA UNAVAILABLE")
        {
         g_last_status="MARKET DATA UNAVAILABLE";
         Print("VWAP Grid: ",g_last_status);
        }
      ResearchMarket(tick,macro,micro,ladder,can_start);
      RenderDashboard(tick,macro,micro,ladder,g_last_status);
      return;
     }

   // The regime is directional and affects exposure only, never protection.
   const double midpoint=tick.bid+(tick.ask-tick.bid)*0.5;
   const VG_DIRECTION macro_direction=(midpoint>macro.value ? VG_BUY :
                                        (midpoint<macro.value ? VG_SELL : VG_NEUTRAL));
   if(Planning_Policy==ADAPTIVE_17)
     {
      g_market.ExtendedSnapshot(g_extended_ladder);
      g_extended_signals.Evaluate(tick.bid,tick.ask,macro,g_extended_ladder,
                                 can_start && g_regime.Allowed(macro_direction),signal);
     }
   else g_signals.Evaluate(tick.bid,tick.ask,macro,micro,ladder,Entry_Mode,Standard_Deviation,
                           can_start && g_regime.Allowed(macro_direction),signal);
   g_basket.ResearchCrossings(tick,macro,g_regime.Allowed(g_basket.Direction()));
   if(can_start && signal.direction!=VG_NEUTRAL)
     {
      VGRegimeDecision context; ZeroMemory(context);
      if(vg_research.Enabled() || Planning_Policy==ADAPTIVE_17) g_regime.Snapshot(signal.direction,context);
      g_basket.Start(tick,signal,ladder,micro,context,g_extended_ladder);
     }
   else if(!can_start) g_basket.ConsiderAddition(tick,macro,g_regime.Allowed(g_basket.Direction()) &&
                                                (Planning_Policy!=ADAPTIVE_17 || g_extended_ladder.classified));
   if(!MQLInfoInteger(MQL_OPTIMIZATION) &&
      (signal.direction!=VG_NEUTRAL || signal.reason!=g_last_status))
      PrintFormat("VWAP Grid: %s | direction=%s pivot=%s quote=%s",
                  signal.reason,EnumToString(signal.direction),
                  signal.pivot_index>=0 ? DoubleToString(signal.pivot,_Digits) : "n/a",
                  signal.pivot_index>=0 ? DoubleToString(signal.quote,_Digits) : "n/a");
   g_last_status=signal.reason;
   ResearchMarket(tick,macro,micro,ladder,can_start);
   RenderDashboard(tick,macro,micro,ladder,g_last_status);
  }

void OnDeinit(const int reason)
  {
   g_basket.Shutdown();
   vg_research.Shutdown();
   g_dashboard.Shutdown();
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,const MqlTradeResult &result)
  {
   g_basket.TradeChanged();
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   g_dashboard.Event(id,sparam);
  }
