#property version "0.010"
#property description "VWAP Adaptive Grid - adaptive basket development slice"
#include "VWAPGrid\MarketData.mqh"
#include "VWAPGrid\Signals.mqh"
#include "VWAPGrid\BasketEngine.mqh"
#include "VWAPGrid\MarketRegime.mqh"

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

VGConfig g_config;
CVGMarketData g_market;
CVGEntrySignals g_signals;
CVGBasketEngine g_basket;
CVGMarketRegime g_regime;
string g_last_status="";
bool g_diagnostic_ui=false;

int OnInit()
  {
   g_config.macro_tf=Macro_Timeframe;
   g_config.pivot_tf=Pivot_Timeframe;
   g_config.micro_tf=Micro_Timeframe;
   g_config.pivot_type=Pivot_Type;
   g_config.entry_mode=Entry_Mode;
   g_config.deviation=Standard_Deviation;
   g_config.initial_lot=Initial_Lot;
   g_config.max_levels=Grid_Max_Levels;
   g_config.fixed_tp_max=Fixed_TP_Max_Level;
   g_config.recovery_offset=Recovery_Offset_Levels;
   g_config.trailing_offset=Trailing_Offset_Levels;
   g_config.invalidation_offset=Invalidation_Offset_Levels;
   g_config.regime_filter=Market_Regime_Filter;
   g_config.loss_cap=Max_Grid_Loss_Money;
   g_config.magic=Magic_Number;
   g_config.show_visuals=Show_Visuals;
   string reason;
   if(!VGValidateConfig(g_config,reason))
     {
      Print("VWAP Grid: ",reason);
      return INIT_PARAMETERS_INCORRECT;
     }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("VWAP Grid: hedging account required");
      return INIT_FAILED;
     }
   g_market.Reset();
   g_regime.Init(g_config);
   g_signals.Reset();
   g_last_status="";
   g_diagnostic_ui=Show_Visuals && !MQLInfoInteger(MQL_OPTIMIZATION) &&
                  (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
   if(!g_basket.Init(_Symbol,g_config)) return INIT_FAILED;
   Print("VWAP Grid development: adaptive basket with directional regime and pressure trailing; recovery/dashboard QA pending. Tester/Demo QA only.");
   return INIT_SUCCEEDED;
  }

void OnTick()
  {
   MqlTick tick;
   VGVWAPSnapshot macro,micro;
   VGPivotLadder ladder;
   VGEntrySignal signal;
   if(!SymbolInfoTick(_Symbol,tick) || !VGValidQuote(tick.bid,tick.ask)) return;
   const bool can_start=g_basket.Manage(tick);
   g_regime.Refresh(_Symbol,tick.time);
   if(!g_market.Refresh(_Symbol,g_config,tick.time,macro,micro,ladder))
     {
      g_signals.Reset();
      if(!can_start && macro.valid)
         g_basket.ConsiderAddition(tick,macro,g_regime.Allowed(g_basket.Direction()));
      else g_basket.PauseAdds();
      if(g_last_status!="MARKET DATA UNAVAILABLE")
        {
         g_last_status="MARKET DATA UNAVAILABLE";
         Print("VWAP Grid: ",g_last_status);
        }
      if(g_diagnostic_ui) Comment("VWAP Adaptive Grid | Development\nMARKET DATA UNAVAILABLE\nProtection remains active");
      return;
     }

   // The regime is directional and affects exposure only, never protection.
   const double midpoint=tick.bid+(tick.ask-tick.bid)*0.5;
   const VG_DIRECTION macro_direction=(midpoint>macro.value ? VG_BUY :
                                        (midpoint<macro.value ? VG_SELL : VG_NEUTRAL));
   g_signals.Evaluate(tick.bid,tick.ask,macro,micro,ladder,Entry_Mode,Standard_Deviation,
                      can_start && g_regime.Allowed(macro_direction),signal);
   if(can_start && signal.direction!=VG_NEUTRAL) g_basket.Start(tick,signal,ladder);
   else if(!can_start) g_basket.ConsiderAddition(tick,macro,g_regime.Allowed(g_basket.Direction()));
   if(!MQLInfoInteger(MQL_OPTIMIZATION) &&
      (signal.direction!=VG_NEUTRAL || signal.reason!=g_last_status))
      PrintFormat("VWAP Grid: %s | direction=%s pivot=%s quote=%s",
                  signal.reason,EnumToString(signal.direction),
                  signal.pivot_index>=0 ? DoubleToString(signal.pivot,_Digits) : "n/a",
                  signal.pivot_index>=0 ? DoubleToString(signal.quote,_Digits) : "n/a");
   g_last_status=signal.reason;
   if(g_diagnostic_ui)
      Comment("VWAP Adaptive Grid | Development\n",
              "Macro VWAP: ",DoubleToString(macro.value,_Digits),"\n",
              "Micro VWAP: ",DoubleToString(micro.value,_Digits),"\n",
              "Upper: ",DoubleToString(micro.value+Standard_Deviation*micro.sigma,_Digits),
              "  Lower: ",DoubleToString(micro.value-Standard_Deviation*micro.sigma,_Digits),"\n",
              "Pivots: ",IntegerToString(ladder.count)," | ",signal.reason,
              "\nBasket: ",g_basket.State()," | BUY ",g_regime.State(VG_BUY),
              " | SELL ",g_regime.State(VG_SELL));
  }

void OnDeinit(const int reason)
  {
   g_basket.Shutdown();
   if(g_diagnostic_ui) Comment("");
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,const MqlTradeResult &result)
  {
   g_basket.TradeChanged();
  }
