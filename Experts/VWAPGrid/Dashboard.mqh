#ifndef VWAP_GRID_DASHBOARD_MQH
#define VWAP_GRID_DASHBOARD_MQH
#include "BasketEngine.mqh"
#include "MarketRegime.mqh"

#define VG_VISUAL_SEGMENTS 360
#define VG_FREEZE_BOXES 64
#define VG_PANEL_MAX_ROWS 42

const color VG_BACKGROUND=C'44,45,50';
const color VG_PANEL=C'31,33,38';
const color VG_ACCENT=C'38,166,154';
const color VG_BUY_COLOR=C'32,178,170';
const color VG_SELL_COLOR=C'239,83,80';
const color VG_INFO=C'156,186,240';
const color VG_HIGHLIGHT=C'255,215,49';
const color VG_TEXT=C'225,232,241';
const color VG_MUTED=C'117,128,143';

// Panel-only palette: independent of Pandora chart and price overlays.
const color VG_UI_SURFACE=C'16,23,34';
const color VG_UI_HEADER=C'24,35,50';
const color VG_UI_BORDER=C'62,82,104';
const color VG_UI_SECTION=C'116,179,239';
const color VG_UI_LABEL=C'166,181,199';
const color VG_UI_VALUE=C'234,241,249';
const color VG_UI_POSITIVE=C'65,211,158';
const color VG_UI_NEGATIVE=C'255,108,119';
const color VG_UI_WARNING=C'247,190,87';

struct VGPanelRow
  {
   string label,value;
   color shade;
   bool heading;
  };

struct VGObjectCache
  {
   string name;
   ENUM_OBJECT type;
   string text;
   color shade;
   int x,y,w,h,size,style,width;
   bool selectable,visible;
   datetime t1,t2;
   double p1,p2;
  };

class CVGDashboard
  {
private:
   bool m_enabled,m_tester,m_minimized,m_dirty,m_details;
   int m_panel_page,m_panel_pages;
   int m_panel_height,m_row_step,m_row_font,m_panel_width;
   string m_prefix,m_pref;
   int m_x,m_y,m_digits,m_segment,m_freeze_id;
   ulong m_last_refresh;
   datetime m_last_minute,m_macro_anchor,m_micro_anchor,m_freeze_start;
   double m_macro,m_micro,m_upper,m_lower;
   bool m_previous_macro,m_previous_micro,m_freezing;
   VGObjectCache m_cache[];
   ENUM_CHART_PROPERTY_INTEGER m_style_props[14];
   long m_style_old[14],m_style_new[14];
   int m_style_count;
   bool m_have_view;
   datetime m_view_time;
   VGVWAPSnapshot m_view_macro,m_view_micro;
   VGPivotLadder m_view_ladder;
   VGBasketView m_view_basket;
   VG_DIRECTION m_view_direction;
   VGRegimeDecision m_view_regime;
   string m_view_regime_name,m_view_signal;
   double m_view_deviation;

   string Name(const string key) { return m_prefix+key; }

   int Find(const string key,const ENUM_OBJECT kind)
     {
      const string name=Name(key);
      for(int i=0;i<ArraySize(m_cache);i++)
         if(m_cache[i].name==name) return i;
      const int at=ArraySize(m_cache);
      if(ArrayResize(m_cache,at+1,128)!=at+1) return -1;
      m_cache[at].name=name; m_cache[at].type=kind;
      m_cache[at].text=""; m_cache[at].shade=clrNONE;
      m_cache[at].x=-99999; m_cache[at].y=-99999;
      m_cache[at].w=-1; m_cache[at].h=-1; m_cache[at].size=-1;
      m_cache[at].style=-1; m_cache[at].width=-1;
      m_cache[at].selectable=false; m_cache[at].visible=false;
      m_cache[at].t1=0; m_cache[at].t2=0;
      m_cache[at].p1=EMPTY_VALUE; m_cache[at].p2=EMPTY_VALUE;
      return at;
     }

   bool Ensure(const int i,const datetime t1=0,const double p1=0.0,
               const datetime t2=0,const double p2=0.0)
     {
      if(i<0) return false;
      if(m_cache[i].visible) return true;
      const string n=m_cache[i].name;
      bool created=ObjectCreate(0,n,m_cache[i].type,0,t1,p1,t2,p2);
      if(!created && ObjectFind(0,n)<0) return false;
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_SELECTED,false);
      // Price/time overlays belong behind foreground panel controls. Z-order
      // controls click priority, not the visual stacking of chart objects.
      const ENUM_OBJECT kind=m_cache[i].type;
      ObjectSetInteger(0,n,OBJPROP_BACK,kind==OBJ_HLINE || kind==OBJ_TEXT ||
                       kind==OBJ_TREND || kind==OBJ_RECTANGLE);
      m_cache[i].visible=true;
      m_cache[i].text="";
      m_cache[i].shade=clrNONE;
      m_cache[i].x=-99999; m_cache[i].y=-99999;
      m_cache[i].w=-1; m_cache[i].h=-1;
      m_cache[i].size=-1; m_cache[i].style=-1; m_cache[i].width=-1;
      m_cache[i].t1=0; m_cache[i].t2=0;
      m_cache[i].p1=EMPTY_VALUE; m_cache[i].p2=EMPTY_VALUE;
      m_dirty=true;
      return true;
     }

   void DeleteKey(const string key)
     {
      const string name=Name(key);
      for(int i=0;i<ArraySize(m_cache);i++)
         if(m_cache[i].name==name && m_cache[i].visible)
           {
            ObjectDelete(0,name); m_cache[i].visible=false; m_dirty=true;
            return;
           }
     }

   void Shade(const int i,const color value)
     {
      if(m_cache[i].shade==value) return;
      if(ObjectSetInteger(0,m_cache[i].name,OBJPROP_COLOR,value))
        { m_cache[i].shade=value; m_dirty=true; }
     }

   void Text(const int i,const string value)
     {
      if(m_cache[i].text==value) return;
      if(ObjectSetString(0,m_cache[i].name,OBJPROP_TEXT,value))
        { m_cache[i].text=value; m_dirty=true; }
     }

   void XY(const int i,const int x,const int y)
     {
      const string n=m_cache[i].name;
      if(m_cache[i].x!=x && ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x))
        { m_cache[i].x=x; m_dirty=true; }
      if(m_cache[i].y!=y && ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y))
        { m_cache[i].y=y; m_dirty=true; }
     }

   void Size(const int i,const int w,const int h)
     {
      const string n=m_cache[i].name;
      if(m_cache[i].w!=w && ObjectSetInteger(0,n,OBJPROP_XSIZE,w))
        { m_cache[i].w=w; m_dirty=true; }
      if(m_cache[i].h!=h && ObjectSetInteger(0,n,OBJPROP_YSIZE,h))
        { m_cache[i].h=h; m_dirty=true; }
     }

   void Font(const int i,const int size)
     {
      if(m_cache[i].size==size) return;
      const string n=m_cache[i].name;
      ObjectSetString(0,n,OBJPROP_FONT,"Trebuchet MS");
      ObjectSetInteger(0,n,OBJPROP_FONTSIZE,size);
      m_cache[i].size=size; m_dirty=true;
     }

   void Move(const int i,const datetime t1,const double p1,const datetime t2=0,const double p2=0.0)
     {
      const string n=m_cache[i].name;
      if(m_cache[i].t1!=t1 || m_cache[i].p1!=p1)
         if(ObjectMove(0,n,0,t1,p1)) { m_cache[i].t1=t1; m_cache[i].p1=p1; m_dirty=true; }
      if(t2>0 && (m_cache[i].t2!=t2 || m_cache[i].p2!=p2))
         if(ObjectMove(0,n,1,t2,p2)) { m_cache[i].t2=t2; m_cache[i].p2=p2; m_dirty=true; }
     }

   void LineStyle(const int i,const int width,const ENUM_LINE_STYLE style)
     {
      const string n=m_cache[i].name;
      if(m_cache[i].width!=width)
        { ObjectSetInteger(0,n,OBJPROP_WIDTH,width); m_cache[i].width=width; m_dirty=true; }
      if(m_cache[i].style!=(int)style)
        { ObjectSetInteger(0,n,OBJPROP_STYLE,style); m_cache[i].style=(int)style; m_dirty=true; }
     }

   void Box(const string key,const int x,const int y,const int w,const int h,
            const color bg,const bool drag=false)
     {
      const int i=Find(key,OBJ_RECTANGLE_LABEL);
      if(i<0) return;
      const bool fresh=!m_cache[i].visible;
      if(!Ensure(i)) return;
      if(fresh)
        {
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_BGCOLOR,bg);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_BORDER_TYPE,BORDER_FLAT);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_SELECTABLE,drag);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_ZORDER,drag ? 2 : 0);
        }
      XY(i,x,y); Size(i,w,h); Shade(i,VG_UI_BORDER);
     }

   void Label(const string key,const int x,const int y,const string value,const color shade,
              const int font=9)
     {
      const int i=Find(key,OBJ_LABEL);
      if(i<0) return;
      const bool fresh=!m_cache[i].visible;
      if(!Ensure(i)) return;
      if(fresh)
        {
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
        }
      XY(i,x,y); Font(i,font); Shade(i,shade); Text(i,value);
     }

   void PanelButton(const string key,const int offset,const int width,const string caption)
     {
      const int i=Find(key,OBJ_BUTTON);
      if(i<0) return;
      const bool fresh=!m_cache[i].visible;
      if(!Ensure(i)) return;
      if(fresh)
        {
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_BGCOLOR,VG_UI_HEADER);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_BORDER_COLOR,VG_UI_BORDER);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_ZORDER,3);
        }
      XY(i,m_x+offset,m_y+3); Size(i,width,19);
      Font(i,9); Shade(i,VG_UI_VALUE); Text(i,caption);
     }

   void AddRow(VGPanelRow &rows[],int &count,const string label,const string value,
               const color shade,const bool heading=false)
     {
      if(count>=ArraySize(rows)) return;
      rows[count].label=label; rows[count].value=value;
      rows[count].shade=shade; rows[count].heading=heading;
      count++;
     }

   // MQL5 default arguments require compile-time constants. Keep the
   // palette in one place and forward through an overload instead.
   void AddRow(VGPanelRow &rows[],int &count,const string label,const string value)
     { AddRow(rows,count,label,value,VG_UI_VALUE,false); }

   void Section(VGPanelRow &rows[],int &count,const string label)
     { AddRow(rows,count,label,"",VG_UI_SECTION,true); }

   void PaintRow(const int row,const VGPanelRow &data)
     {
      const string r=IntegerToString(row);
      const int y=m_y+30+row*m_row_step;
      Label("row_l"+r,m_x+10,y,Short(data.label,m_panel_width<300 ? 17 : 24),data.heading ? VG_UI_SECTION : VG_UI_LABEL,m_row_font);
      if(data.heading) DeleteKey("row_v"+r);
      else Label("row_v"+r,m_x+(m_panel_width<300 ? 106 : 132),y,Short(data.value,m_panel_width<300 ? 20 : 29),data.shade,m_row_font);
     }

   string BasketPhase(const VGBasketView &basket)
     {
      if(basket.phase==VG_RECOVERY) return "RECOVERY REQUIRED";
      if(basket.phase==VG_CLOSING) return "CLOSING";
      if(basket.phase==VG_OPENING) return "OPENING";
      if(basket.phase==VG_FLAT) return "FLAT";
      if(basket.profit_active || basket.trailing_armed) return "PROTECTION";
      return "ACCUMULATION";
     }

   string ExitName(const VGBasketView &basket)
     {
      return basket.exit_policy==ADAPTIVE ?
         "ADAPTIVE / "+DoubleToString(basket.profit_lock_percent,1)+"%" : "STRUCTURAL";
     }

   string PlanningName(const VGBasketView &basket)
     {
      if(basket.planning_policy==ADAPTIVE_17) return "ADAPTIVE 17";
      if(basket.planning_policy==RECOVERY_EFFICIENT) return "RECOVERY EFFICIENT";
      if(basket.requested_policy==RECOVERY_EFFICIENT && basket.planning_policy==RISK_NORMALIZED)
         return "NORMALIZED (fallback)";
      return basket.planning_policy==RISK_NORMALIZED ?
         "NORMALIZED / "+DoubleToString(basket.risk_percent,2)+"%" : "LEGACY";
     }

   string RiskAmount(const double value)
     { return VGValidNumber(value) ? DoubleToString(value,2) : "n/a"; }

   string DepthText(const VGBasketView &basket)
     {
      return basket.active ?
         (basket.structural_max>0 ? IntegerToString(basket.structural_max) : "n/a")+" / "+
         IntegerToString(basket.plan.depth)+" / "+IntegerToString(basket.executed) : "n/a";
     }

   string GeometryText(const VGBasketView &basket)
     {
      if(!basket.active) return "n/a";
      string text="";
      for(int level=1;level<=basket.plan.depth;level++)
        {
         const int bit=1<<(level-1);
         string state="P";
         if(!VGLevelSelected(basket.plan,level)) state="X";
         else if((basket.filled_mask&bit)!=0) state="F";
         else if(level<basket.deepest) state="R";
         else if((basket.missed_mask&bit)!=0) state="M";
         text+=(text=="" ? "" : " ")+IntegerToString(level)+state;
        }
      return text;
     }

   void GeometryRows(VGPanelRow &rows[],int &n,const VGBasketView &basket,
                     const VGVWAPSnapshot &micro)
     {
      if(basket.requested_policy==ADAPTIVE_17)
        {
         AddRow(rows,n,"Add control",basket.add_control);
         AddRow(rows,n,"Cost quality",EnumToString(basket.cost_quality));
         AddRow(rows,n,"Reserve / ceiling",RiskAmount(basket.reserved_risk)+" / "+RiskAmount(basket.strategy_ceiling));
         if(basket.active)
           {
            AddRow(rows,n,"Plan / fills",IntegerToString(VGPlannedCount(basket.plan))+" / "+IntegerToString(basket.executed));
            if(m_details)
              {
               AddRow(rows,n,"Frozen RBR / NRD",RiskAmount(basket.geometry_rbr)+" / "+RiskAmount(basket.geometry_nrd));
               AddRow(rows,n,"Frozen NSC / ASE",RiskAmount(basket.geometry_nsc)+" / "+RiskAmount(basket.geometry_ase));
              }
           }
         else AddRow(rows,n,"Pivot volatility",basket.current_extended.classified ? "READY" : "WARMUP");
         return;
        }
      if(basket.requested_policy!=RECOVERY_EFFICIENT) return;
      string rule=(basket.geometry_rule==RECOVERY_FIRST ? "RECOVERY FIRST" :
                   (basket.geometry_rule==COVERAGE_FIRST ? "COVERAGE FIRST" : "SPACING FIRST"));
      AddRow(rows,n,"Rule / multi",rule+" / "+(basket.prefer_multi_entry ? "YES" : "NO"));
      if(!basket.active)
        {
         const bool ready=basket.volatility_ready;
         AddRow(rows,n,"Volatility",ready ? "READY" : "WARMUP",ready ? VG_UI_POSITIVE : VG_UI_WARNING);
         return;
        }
      string vol=(basket.volatility_ready ? "READY" : "WARMUP");
      if(basket.geometry_fallback==VG_GEOMETRY_VOLATILITY) vol="FALLBACK: VOLATILITY";
      else if(basket.geometry_fallback==VG_GEOMETRY_METRICS) vol="FALLBACK: METRICS";
      AddRow(rows,n,"Volatility / plan",vol,basket.geometry_fallback==VG_GEOMETRY_NONE ? VG_UI_VALUE : VG_UI_WARNING);
      AddRow(rows,n,"Geometry F/P/X/R/M",GeometryText(basket));
      AddRow(rows,n,"Plan / fills / pressure",IntegerToString(VGPlannedCount(basket.plan))+" / "+
             IntegerToString(basket.executed)+" / "+IntegerToString(basket.depth));
      AddRow(rows,n,"Initial risk / sigma",RiskAmount(basket.initial_risk)+" / "+RiskAmount(basket.planning_sigma));
      AddRow(rows,n,"Frozen RBR / NRD",RiskAmount(basket.geometry_rbr)+" / "+RiskAmount(basket.geometry_nrd));
      AddRow(rows,n,"Frozen NSC / ASE",RiskAmount(basket.geometry_nsc)+" / "+RiskAmount(basket.geometry_ase));
     }

   string RemainingText(const VGBasketView &basket)
     {
      return RiskAmount(basket.remaining_risk)+
         (basket.remaining_stale && VGValidNumber(basket.remaining_risk) ? " (last)" : "");
     }

   string SyncText(const VGBasketView &basket)
     {
      return basket.profit_active ?
         IntegerToString(basket.protection.confirmed)+"/"+IntegerToString(basket.protection.members)+" confirmed" : "not active";
     }

   int BuildPanelRows(VGPanelRow &rows[],const VGVWAPSnapshot &macro,const VGVWAPSnapshot &micro,
                      const VGBasketView &basket,const VG_DIRECTION direction,
                      const VGRegimeDecision &regime,const string regime_name)
     {
      int n=0;
      const bool flat=(basket.phase==VG_FLAT);
      const bool normalized=VGNormalizedPolicy(basket.planning_policy);
      const bool geometry=(basket.requested_policy==RECOVERY_EFFICIENT || basket.requested_policy==ADAPTIVE_17);
      const bool adaptive=(basket.exit_policy==ADAPTIVE);
      const string account=m_tester ? "TESTER" :
         (AccountInfoInteger(ACCOUNT_TRADE_MODE)==ACCOUNT_TRADE_MODE_DEMO ? "DEMO" : "REAL");
      const color regime_color=(regime_name=="FREEZE" ? VG_UI_NEGATIVE :
                              (regime_name=="NORMAL" ? VG_UI_POSITIVE : VG_UI_WARNING));
      const color phase_color=(basket.phase==VG_RECOVERY || basket.phase==VG_CLOSING ?
                               VG_UI_WARNING : VG_UI_VALUE);
      const string vwap=Price(macro.valid ? macro.value : EMPTY_VALUE)+" / "+
                         Price(micro.valid ? micro.value : EMPTY_VALUE);
      if(m_details)
        {
         Section(rows,n,"MARKET / DIAGNOSTICS");
         AddRow(rows,n,"Mode",account+" / HEDGING");
         AddRow(rows,n,"Profile",basket.profile_name);
         AddRow(rows,n,"Macro / regime",DirectionName(direction)+" / "+regime_name,regime_color);
         AddRow(rows,n,"Macro/Pivot/Micro",EnumToString(basket.macro_tf)+"/"+EnumToString(basket.pivot_tf)+"/"+EnumToString(basket.micro_tf));
         AddRow(rows,n,"VWAP Macro / Pivot",vwap);
         AddRow(rows,n,"KER / BW / P80",regime.known ?
            DoubleToString(regime.adverse_ker,2)+" / "+DoubleToString(regime.expansion,5)+" / "+DoubleToString(regime.p80,5) : "warming up");
         AddRow(rows,n,"Cost estimate",basket.cost_quality==VG_COST_UNAVAILABLE ? "UNAVAILABLE" : (basket.cost_known ? "ESTIMATED" : "PROVISIONAL"),
                basket.cost_known ? VG_UI_LABEL : VG_UI_WARNING);
         if(basket.requested_policy==ADAPTIVE_17 || basket.memory_buy+basket.memory_sell>0 || !basket.memory_ready)
           {
            Section(rows,n,"STRUCTURAL MEMORY");
            AddRow(rows,n,"State",basket.memory_status,basket.memory_status=="READY" ? VG_UI_VALUE : VG_UI_WARNING);
            AddRow(rows,n,"BUY / SELL",basket.memory_ready ? IntegerToString(basket.memory_buy)+" / "+IntegerToString(basket.memory_sell) : "n/a");
            if(basket.memory_ready && basket.memory_buy>0)
               AddRow(rows,n,"BUY I / R",Price(basket.memory_buy_i)+" / "+Price(basket.memory_buy_r)+" "+StringSubstr(basket.memory_buy_cause,14));
            if(basket.memory_ready && basket.memory_sell>0)
               AddRow(rows,n,"SELL I / R",Price(basket.memory_sell_i)+" / "+Price(basket.memory_sell_r)+" "+StringSubstr(basket.memory_sell_cause,14));
           }
         Section(rows,n,"PLAN / VALUATION");
         AddRow(rows,n,"Policy",PlanningName(basket));
         GeometryRows(rows,n,basket,micro);
         if(!flat && basket.active)
           {
            if(!geometry) AddRow(rows,n,"Max / plan / fills",DepthText(basket));
            AddRow(rows,n,"Reached / deepest",IntegerToString(basket.depth)+" / "+IntegerToString(basket.deepest));
            if(normalized)
              {
               AddRow(rows,n,"Initiation equity",RiskAmount(basket.initiation_equity));
               AddRow(rows,n,"Budget / live risk",RiskAmount(basket.risk_budget)+" / "+RiskAmount(basket.actual_risk),
                      basket.risk_overrun ? VG_UI_NEGATIVE : VG_UI_VALUE);
               const double util=(VGValidNumber(basket.remaining_risk) && VGValidNumber(basket.risk_budget) &&
                                  basket.risk_budget>0.0 ? 100.0*basket.remaining_risk/basket.risk_budget : EMPTY_VALUE);
               AddRow(rows,n,"Remaining plan",RemainingText(basket));
               AddRow(rows,n,"Plan use / quality",VGValidNumber(util) ?
                      DoubleToString(util,1)+"%"+(basket.remaining_stale ? " (last)" : "") : "n/a");
              }
            AddRow(rows,n,"Plan loss / margin",RiskAmount(basket.planned_loss)+" / "+RiskAmount(basket.planned_margin));
            Section(rows,n,"BASKET / PROTECTION");
            AddRow(rows,n,"Phase",BasketPhase(basket),phase_color);
            AddRow(rows,n,"Exposure",DoubleToString(basket.volume,2)+" lots");
            AddRow(rows,n,"Floating / net",basket.net_known ? Money(basket.floating)+" / "+Money(basket.net) : "n/a");
            AddRow(rows,n,adaptive ? "BE / activation" : "BE / TP",Price(basket.be)+" / "+Price(basket.tp));
            AddRow(rows,n,"Stop / invalidation",Price(basket.trail)+" / "+Price(basket.invalidation));
            if(adaptive && basket.profit_active)
              {
               AddRow(rows,n,"Peak / target",Money(basket.protection.peak)+" / "+Money(basket.protection.desired));
               AddRow(rows,n,"Group / broker lock",Money(basket.protection.group_net)+" / "+Money(basket.protection.broker_net));
               AddRow(rows,n,"Broker SL sync",SyncText(basket));
              }
           }
         else
           AddRow(rows,n,"Phase",BasketPhase(basket),phase_color);
         AddRow(rows,n,"Exit policy",ExitName(basket));
         return n;
        }

      // Main is an operational summary, not a second diagnostics page.
      // All amounts are read-only estimates; unknowns are never shown as zero.
      AddRow(rows,n,"Profile",basket.profile_name+" "+
             StringSubstr(EnumToString(basket.macro_tf),7)+"/"+
             StringSubstr(EnumToString(basket.pivot_tf),7)+"/"+
             StringSubstr(EnumToString(basket.micro_tf),7));
      AddRow(rows,n,"Market",DirectionName(direction)+" / "+regime_name,regime_color);
      AddRow(rows,n,"Basket",(basket.active ? DirectionName(basket.plan.direction)+" / " : "")+
             BasketPhase(basket),phase_color);
      if(basket.memory_status!="READY") AddRow(rows,n,"Memory",basket.memory_status,VG_UI_WARNING);
      if(!basket.active)
        {
         AddRow(rows,n,"Strategy",PlanningName(basket));
         if(basket.requested_policy==ADAPTIVE_17 && basket.cost_quality!=VG_COST_KNOWN)
            AddRow(rows,n,"Costs",basket.cost_quality==VG_COST_PROVISIONAL ? "LEARNING" : "UNAVAILABLE",VG_UI_WARNING);
         return n;
        }
      AddRow(rows,n,"Net P/L",basket.net_known ? Money(basket.net) : "n/a",
             !basket.net_known ? VG_UI_LABEL : (basket.net<0.0 ? VG_UI_NEGATIVE : VG_UI_POSITIVE));
      AddRow(rows,n,"Grid fills",IntegerToString(basket.executed)+" / "+IntegerToString(VGPlannedCount(basket.plan)));
      if(normalized)
         AddRow(rows,n,"Risk / budget",RiskAmount(basket.actual_risk)+" / "+RiskAmount(basket.risk_budget),
                basket.risk_overrun ? VG_UI_NEGATIVE : (VGValidNumber(basket.actual_risk) ? VG_UI_VALUE : VG_UI_WARNING));
      else AddRow(rows,n,"Plan loss",RiskAmount(basket.planned_loss));
      if(basket.requested_policy==ADAPTIVE_17)
         AddRow(rows,n,"Additions",basket.add_control,basket.add_control=="ACTIVE" ? VG_UI_VALUE : VG_UI_WARNING);
      if(adaptive && basket.profit_active)
        {
         const bool synced=basket.protection.members>0 && basket.protection.confirmed==basket.protection.members;
         AddRow(rows,n,"Protection",synced ? "ACTIVE / SYNCED" : "ACTIVE / PENDING",synced ? VG_UI_POSITIVE : VG_UI_WARNING);
         AddRow(rows,n,"Broker lock est.",Money(basket.protection.broker_net),
                VGValidNumber(basket.protection.broker_net) && synced ? VG_UI_VALUE : VG_UI_WARNING);
        }
      else AddRow(rows,n,"Protection",basket.trailing_armed ? "TRAILING" : "WAITING",
                  basket.trailing_armed ? VG_UI_POSITIVE : VG_UI_LABEL);
      return n;
     }

   string Money(const double value)
     {
      if(!VGValidNumber(value)) return "n/a";
      return (value>0.0 ? "+" : "")+DoubleToString(value,2);
     }

   string Price(const double value)
     { return VGValidNumber(value) ? DoubleToString(value,m_digits) : "n/a"; }

   string Short(const string value,const int limit)
     { return StringLen(value)>limit ? StringSubstr(value,0,limit-3)+"..." : value; }

   color DirectionColor(const VG_DIRECTION direction)
     { return direction==VG_BUY ? VG_BUY_COLOR : (direction==VG_SELL ? VG_SELL_COLOR : VG_MUTED); }

   string DirectionName(const VG_DIRECTION direction)
     { return direction==VG_BUY ? "BUY" : (direction==VG_SELL ? "SELL" : "NEUTRAL"); }

   void Horizontal(const string key,const double price,const string label,const datetime time,
                   const color shade,const int width,const ENUM_LINE_STYLE style)
     {
      if(!VGValidNumber(price)) { DeleteKey(key); DeleteKey(key+"_txt"); return; }
      const int i=Find(key,OBJ_HLINE);
      if(Ensure(i,time,price))
        { Move(i,time,price); Shade(i,shade); LineStyle(i,width,style); }
      // Keep the reference line but remove unnecessary labels on Main.
      if(label=="") { DeleteKey(key+"_txt"); return; }
      const int j=Find(key+"_txt",OBJ_TEXT);
      if(j<0) return;
      const bool fresh=!m_cache[j].visible;
      if(!Ensure(j,time,price)) return;
      if(fresh) ObjectSetInteger(0,m_cache[j].name,OBJPROP_ANCHOR,ANCHOR_LEFT_LOWER);
      Move(j,time,price); Font(j,8); Shade(j,shade); Text(j,label);
     }

   void Segment(const string key,const datetime a,const double x,const datetime b,const double y,
                const color shade,const int width,const ENUM_LINE_STYLE style)
     {
      const int i=Find(key,OBJ_TREND);
      if(i<0) return;
      const bool fresh=!m_cache[i].visible;
      if(!Ensure(i,a,x,b,y)) return;
      if(fresh)
        {
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_RAY_LEFT,false);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_RAY_RIGHT,false);
        }
      Move(i,a,x,b,y); Shade(i,shade); LineStyle(i,width,style);
     }

   void VWAPLines(const datetime minute,const VGVWAPSnapshot &macro,const VGVWAPSnapshot &micro,
                  const double deviation)
     {
      if(minute<=0) return;
      if(m_last_minute>0 && minute==m_last_minute && !m_previous_macro && !m_previous_micro)
         m_last_minute=0;
      const bool fresh=minute!=m_last_minute;
      if(fresh)
        {
         const string suffix=IntegerToString(m_segment);
         DeleteKey("vm"+suffix); DeleteKey("vi"+suffix);
         DeleteKey("vu"+suffix); DeleteKey("vl"+suffix);
         if(m_last_minute>0 && minute==m_last_minute+60)
           {
            if(m_previous_macro && macro.valid && macro.anchor==m_macro_anchor)
               Segment("vm"+suffix,m_last_minute,m_macro,minute,macro.value,VG_INFO,2,STYLE_SOLID);
            if(m_previous_micro && micro.valid && micro.anchor==m_micro_anchor)
              {
               Segment("vi"+suffix,m_last_minute,m_micro,minute,micro.value,VG_ACCENT,2,STYLE_SOLID);
               Segment("vu"+suffix,m_last_minute,m_upper,minute,micro.value+deviation*micro.sigma,VG_MUTED,1,STYLE_DOT);
               Segment("vl"+suffix,m_last_minute,m_lower,minute,micro.value-deviation*micro.sigma,VG_MUTED,1,STYLE_DOT);
              }
           }
         m_segment=(m_segment+1)%VG_VISUAL_SEGMENTS;
         m_last_minute=minute;
        }
      m_previous_macro=macro.valid;
      m_previous_micro=micro.valid;
      if(macro.valid) { m_macro=macro.value; m_macro_anchor=macro.anchor; }
      if(micro.valid)
        {
         m_micro=micro.value; m_micro_anchor=micro.anchor;
         m_upper=micro.value+deviation*micro.sigma; m_lower=micro.value-deviation*micro.sigma;
        }
     }

   void Freeze(const datetime now,const bool frozen)
     {
      if(frozen && !m_freezing)
        { m_freezing=true; m_freeze_start=now; DeleteKey("freeze"+IntegerToString(m_freeze_id)); }
      if(!m_freezing) return;
      const string key="freeze"+IntegerToString(m_freeze_id);
      const double high=ChartGetDouble(0,CHART_PRICE_MAX,0);
      const double low=ChartGetDouble(0,CHART_PRICE_MIN,0);
      if(VGValidNumber(high) && VGValidNumber(low) && high>low)
        {
         const int i=Find(key,OBJ_RECTANGLE);
         if(i>=0)
           {
            const bool fresh=!m_cache[i].visible;
            if(Ensure(i,m_freeze_start,high,now,low))
              {
               if(fresh)
                 {
                  ObjectSetInteger(0,m_cache[i].name,OBJPROP_FILL,true);
                  ObjectSetInteger(0,m_cache[i].name,OBJPROP_BACK,true);
                 }
               Shade(i,C'71,57,62'); Move(i,m_freeze_start,high,now,low);
              }
           }
        }
      if(!frozen) { m_freezing=false; m_freeze_id=(m_freeze_id+1)%VG_FREEZE_BOXES; }
     }

   void Style(const ENUM_CHART_PROPERTY_INTEGER property,const long value)
     {
      if(m_style_count>=14) return;
      m_style_props[m_style_count]=property;
      m_style_old[m_style_count]=ChartGetInteger(0,property);
      m_style_new[m_style_count]=value;
      if(ChartSetInteger(0,property,value)) m_style_count++;
     }

   int PanelHeight()
     {
      if(m_minimized) return 25;
      return m_panel_height;
     }

   void Clamp()
     {
      const int w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
      const int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
      m_x=(int)MathMax(0,MathMin(m_x,MathMax(0,w-m_panel_width)));
      m_y=(int)MathMax(0,MathMin(m_y,MathMax(0,h-PanelHeight())));
     }

   void SavePreferences()
     {
      if(m_tester) return;
      GlobalVariableSet(m_pref+".x",(double)m_x);
      GlobalVariableSet(m_pref+".y",(double)m_y);
      GlobalVariableSet(m_pref+".min",m_minimized ? 1.0 : 0.0);
     }

public:
   CVGDashboard(void) { m_enabled=false; }

   bool Enabled() { return m_enabled; }

   void Init(const bool enabled,const ulong magic)
     {
      m_enabled=enabled;
      if(!m_enabled) return;
      m_tester=(bool)MQLInfoInteger(MQL_TESTER);
      m_prefix=StringFormat("VG_%I64u_",magic);
      ulong hash=1469598103934665603;
      const string key=AccountInfoString(ACCOUNT_SERVER)+"|"+_Symbol;
      for(int i=0;i<StringLen(key);i++) { hash^=(ulong)StringGetCharacter(key,i); hash*=1099511628211; }
      m_pref=StringFormat("VGvis_%I64d_%I64u_%I64u",AccountInfoInteger(ACCOUNT_LOGIN),magic,hash);
      // Terminal global variable names are limited to 63 characters.
      if(StringLen(m_pref)>58) m_pref=StringSubstr(m_pref,0,58);
      m_x=12; m_y=24; m_minimized=false; m_details=false; m_panel_page=0; m_panel_pages=1;
      m_panel_height=222; m_row_step=18; m_row_font=9; m_panel_width=350;
      if(!m_tester)
        {
         if(GlobalVariableCheck(m_pref+".x")) m_x=(int)GlobalVariableGet(m_pref+".x");
         if(GlobalVariableCheck(m_pref+".y")) m_y=(int)GlobalVariableGet(m_pref+".y");
         if(GlobalVariableCheck(m_pref+".min")) m_minimized=GlobalVariableGet(m_pref+".min")>0.5;
        }
      m_digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
      m_last_refresh=0; m_last_minute=0; m_segment=0; m_freeze_id=0;
      m_freeze_start=0; m_previous_macro=false; m_previous_micro=false; m_freezing=false;
      m_style_count=0; m_dirty=true; m_have_view=false;
      ArrayResize(m_cache,0);
      ObjectsDeleteAll(0,m_prefix);
      Style(CHART_COLOR_BACKGROUND,VG_BACKGROUND);
      Style(CHART_COLOR_FOREGROUND,C'0,206,209');
      Style(CHART_COLOR_GRID,VG_BACKGROUND);
      Style(CHART_COLOR_CHART_UP,VG_BUY_COLOR);
      Style(CHART_COLOR_CHART_DOWN,VG_SELL_COLOR);
      Style(CHART_COLOR_CANDLE_BULL,VG_BUY_COLOR);
      Style(CHART_COLOR_CANDLE_BEAR,VG_SELL_COLOR);
      Style(CHART_COLOR_CHART_LINE,VG_ACCENT);
      Style(CHART_COLOR_VOLUME,VG_ACCENT);
      Style(CHART_COLOR_BID,VG_ACCENT);
      Style(CHART_COLOR_ASK,VG_SELL_COLOR);
      Style(CHART_COLOR_LAST,VG_INFO);
      Style(CHART_COLOR_STOP_LEVEL,VG_SELL_COLOR);
      Style(CHART_SHOW_GRID,false);
      Clamp();
     }

   bool Due(const datetime now)
     {
      if(!m_enabled) return false;
      const ulong wall=GetTickCount64();
      const datetime minute=VGAnchor(now,PERIOD_M1);
      if(minute==m_last_minute && m_last_refresh>0 && wall-m_last_refresh<250) return false;
      m_last_refresh=wall;
      return true;
     }

   void Render(const datetime now,const VGVWAPSnapshot &macro,const VGVWAPSnapshot &micro,
               const VGPivotLadder &ladder,const VGBasketView &basket,
               const VG_DIRECTION direction,const VGRegimeDecision &regime,
               const string regime_name,const double deviation,const string signal_status)
     {
      if(!m_enabled) return;
      m_have_view=true; m_view_time=now; m_view_macro=macro; m_view_micro=micro;
      m_view_ladder=ladder; m_view_basket=basket; m_view_direction=direction;
      m_view_regime=regime; m_view_regime_name=regime_name;
      m_view_deviation=deviation; m_view_signal=signal_status;
      const datetime minute=VGAnchor(now,PERIOD_M1);
      VWAPLines(minute,macro,micro,deviation);
      Horizontal("macro_now",macro.valid ? macro.value : EMPTY_VALUE,"VWAP "+StringSubstr(EnumToString(basket.macro_tf),7),minute,VG_INFO,1,STYLE_DOT);
      Horizontal("micro_now",micro.valid ? micro.value : EMPTY_VALUE,"VWAP "+StringSubstr(EnumToString(basket.pivot_tf),7),minute,VG_ACCENT,1,STYLE_DOT);
      Horizontal("upper_now",micro.valid ? micro.value+deviation*micro.sigma : EMPTY_VALUE,m_details ? "Upper" : "",minute,VG_MUTED,1,STYLE_DOT);
      Horizontal("lower_now",micro.valid ? micro.value-deviation*micro.sigma : EMPTY_VALUE,m_details ? "Lower" : "",minute,VG_MUTED,1,STYLE_DOT);
      Freeze(now,regime_name=="FREEZE");
      // Current and frozen structure are independently owned; do not draw a
      // second identical ladder when a basket still uses the current period.
      const bool same=basket.active && VGSameLadder(ladder,basket.plan.ladder);
      string invalid_label="Invalidation";
      for(int i=0;i<VG_MAX_PIVOTS;i++)
        {
         const string k=IntegerToString(i);
         if(i<ladder.count && !same)
           {
            string current="P"+IntegerToString(i+1);
            string semantic="";
            if(i<basket.current_extended.count && basket.current_extended.period==ladder.period)
               for(int slot=0;slot<VG_EXTENDED_SLOTS;slot++)
                  if(basket.current_extended.slot_index[slot]==i) semantic+=(semantic=="" ? "" : "/")+VGExtendedLabel(slot);
            if(semantic!="") current=semantic;
            Horizontal("current"+k,ladder.prices[i],(!basket.active || m_details) ? current : "",minute,VG_MUTED,1,STYLE_DOT);
           }
         else { DeleteKey("current"+k); DeleteKey("current"+k+"_txt"); }
         if(basket.active && i<basket.plan.ladder.count)
           {
            string label=m_details ? "F P"+IntegerToString(i+1) : "";
            string semantic="";
            if(basket.planning_policy==ADAPTIVE_17 && i<basket.extended.count)
               for(int slot=0;slot<VG_EXTENDED_SLOTS;slot++)
                  if(basket.extended.slot_index[slot]==i) semantic+=(semantic=="" ? "" : "/")+VGExtendedLabel(slot);
            color shade=VG_MUTED;
            int line_width=1;
            ENUM_LINE_STYLE line_style=STYLE_DOT;
            for(int level=1;level<=basket.plan.depth;level++)
               if(VGLevelIndex(basket.plan,level)==i)
                 {
                  const string entry="E"+IntegerToString(level);
                  const int bit=1<<(level-1);
                  if(!VGLevelSelected(basket.plan,level)) label=m_details ? entry+" excluded" : "";
                  else if((basket.filled_mask&bit)!=0)
                    { label=entry+" filled"; shade=DirectionColor(basket.plan.direction); line_width=2; line_style=STYLE_SOLID; }
                  else if(level<basket.deepest) label=m_details ? entry+" retired" : "";
                  else if((basket.missed_mask&bit)!=0 || level<=basket.depth)
                    { label=entry+" missed"; shade=VG_HIGHLIGHT; line_style=STYLE_DASH; }
                  else { label=entry+" ready"; shade=VG_INFO; line_style=STYLE_DASH; }
                 }
            // The dedicated invalidation overlay already renders this exact price.
            if(i==basket.plan.invalidation_index && basket.invalidation_valid)
              {
               if(m_details && semantic!="") invalid_label=semantic+" invalidation";
               DeleteKey("frozen"+k); DeleteKey("frozen"+k+"_txt"); continue;
              }
            if(m_details && semantic!="") label=semantic+(label=="" ? "" : " "+label);
            Horizontal("frozen"+k,basket.plan.ladder.prices[i],label,minute,shade,line_width,line_style);
           }
         else { DeleteKey("frozen"+k); DeleteKey("frozen"+k+"_txt"); }
        }
      Horizontal("be",basket.be_valid ? basket.be : EMPTY_VALUE,m_details ? "BE "+Money(basket.be_net) : "",minute,VG_HIGHLIGHT,1,STYLE_DOT);
      const bool adaptive=(basket.exit_policy==ADAPTIVE);
      Horizontal("tp",basket.tp_valid ? basket.tp : EMPTY_VALUE,adaptive ? "Activation" : "TP",minute,VG_BUY_COLOR,2,STYLE_SOLID);
      Horizontal("trail",basket.trail_valid ? basket.trail : EMPTY_VALUE,adaptive ? "Group stop" : "Trail",minute,VG_ACCENT,3,STYLE_SOLID);
      Horizontal("invalid",basket.invalidation_valid ? basket.invalidation : EMPTY_VALUE,invalid_label,minute,VG_SELL_COLOR,3,STYLE_SOLID);

      VGPanelRow rows[VG_PANEL_MAX_ROWS];
      int count=BuildPanelRows(rows,macro,micro,basket,direction,regime,regime_name);
      m_panel_width=(int)MathMax(230,MathMin(m_details ? 350 : 310,ChartGetInteger(0,CHART_WIDTH_IN_PIXELS)-12));
      // Fit the normal overview and diagnostics into modest chart heights.
      // At smaller sizes compress row spacing before clamping the panel.
      const int available=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
      m_row_step=(int)MathMax(14,MathMin(18,(available-66)/MathMax(1,count)));
      m_row_font=(m_row_step<17 ? 8 : 9);
      const int capacity=(int)MathMax(1,(available-66)/m_row_step);
      m_panel_pages=(int)MathMax(1,(count+capacity-1)/capacity);
      m_panel_page=(int)MathMin(m_panel_page,m_panel_pages-1);
      const int first=m_panel_page*capacity;
      count=(int)MathMin(count-first,capacity);
      m_panel_height=66+count*m_row_step;
      Clamp();
      Box("panel",m_x,m_y,m_panel_width,PanelHeight(),VG_UI_SURFACE);
      Box("header",m_x+1,m_y+1,m_panel_width-70,23,VG_UI_HEADER,true);
      Label("title",m_x+10,m_y+5,(m_panel_pages>1 || m_panel_width<300 ? "VG v0.5.0" : "VWAP GRID  |  v0.5.0"),VG_UI_SECTION,10);
      PanelButton("toggle",m_panel_width-26,22,m_minimized ? "+" : "-");
      if(m_minimized)
        {
         DeleteKey("details"); DeleteKey("page");
         for(int i=0;i<VG_PANEL_MAX_ROWS;i++)
           { DeleteKey("row_l"+IntegerToString(i)); DeleteKey("row_v"+IntegerToString(i)); }
         DeleteKey("status"); DeleteKey("signal");
        }
      else
        {
         PanelButton("details",m_panel_width-67,39,m_details ? "Main" : "Info");
         if(m_panel_pages>1) PanelButton("page",m_panel_width-109,40,IntegerToString(m_panel_page+1)+"/"+IntegerToString(m_panel_pages));
         else DeleteKey("page");
         for(int i=0;i<count;i++) PaintRow(i,rows[first+i]);
         for(int i=count;i<VG_PANEL_MAX_ROWS;i++)
           { DeleteKey("row_l"+IntegerToString(i)); DeleteKey("row_v"+IntegerToString(i)); }
         const bool urgent=basket.memory_status!="READY" || basket.risk_overrun || basket.phase==VG_RECOVERY || basket.phase==VG_CLOSING;
         const string status=(basket.risk_overrun ? "RISK OVERRUN - ADDITIONS BLOCKED" : basket.status);
         const int footer=m_y+32+count*m_row_step;
         Label("status",m_x+10,footer,Short(status,m_panel_width<300 ? 32 : 49),urgent ? VG_UI_WARNING : VG_UI_SECTION,9);
         Label("signal",m_x+10,footer+15,Short(signal_status,m_panel_width<300 ? 34 : 52),VG_UI_LABEL,8);
        }
      if(m_dirty) { ChartRedraw(); m_dirty=false; }
     }

   void Event(const int id,const string object)
     {
      if(!m_enabled) return;
      if(id==CHARTEVENT_OBJECT_CLICK && object==Name("toggle"))
        {
         m_minimized=!m_minimized;
         ObjectSetInteger(0,object,OBJPROP_STATE,false);
         Clamp(); SavePreferences(); m_last_refresh=0;
        }
      else if(id==CHARTEVENT_OBJECT_CLICK && object==Name("details") && !m_minimized)
        {
         m_details=!m_details; m_panel_page=0;
         ObjectSetInteger(0,object,OBJPROP_STATE,false);
         m_last_refresh=0;
        }
      else if(id==CHARTEVENT_OBJECT_CLICK && object==Name("page") && !m_minimized)
        {
         m_panel_page=(m_panel_page+1)%m_panel_pages;
         ObjectSetInteger(0,object,OBJPROP_STATE,false); m_last_refresh=0;
        }
      else if(id==CHARTEVENT_OBJECT_DRAG && object==Name("header"))
        {
         m_x=(int)ObjectGetInteger(0,object,OBJPROP_XDISTANCE)-1;
         m_y=(int)ObjectGetInteger(0,object,OBJPROP_YDISTANCE)-1;
         ObjectSetInteger(0,object,OBJPROP_SELECTED,false);
         // Invalidate the dragged geometry cache so clamping can restore it.
         const int at=Find("header",OBJ_RECTANGLE_LABEL);
         if(at>=0) { m_cache[at].x=-99999; m_cache[at].y=-99999; }
         Clamp(); SavePreferences(); m_last_refresh=0;
        }
      else if(id==CHARTEVENT_CHART_CHANGE)
        { Clamp(); m_last_refresh=0; }
      else return;
      // Repaint from the last view even without incoming ticks. Do not call
      // market-data or basket decision functions from chart events.
      if(m_have_view)
         Render(m_view_time,m_view_macro,m_view_micro,m_view_ladder,m_view_basket,
                m_view_direction,m_view_regime,m_view_regime_name,m_view_deviation,m_view_signal);
     }

   void Shutdown()
     {
      if(!m_enabled) return;
      SavePreferences();
      ObjectsDeleteAll(0,m_prefix);
      for(int i=0;i<m_style_count;i++)
         if(ChartGetInteger(0,m_style_props[i])==m_style_new[i])
            ChartSetInteger(0,m_style_props[i],m_style_old[i]);
      ChartRedraw();
      ArrayResize(m_cache,0);
      m_enabled=false;
     }
  };

#endif
