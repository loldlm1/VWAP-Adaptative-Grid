#ifndef VWAP_GRID_DASHBOARD_MQH
#define VWAP_GRID_DASHBOARD_MQH
#include "BasketEngine.mqh"
#include "MarketRegime.mqh"
#include "DashboardLayout.mqh"

#define VG_VISUAL_SEGMENTS 360
#define VG_FREEZE_BOXES 64
#define VG_PANEL_MAX_ROWS 48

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

struct VGPriceCaption
  {
   string caption;
   double price;
   color shade;
   bool show;
   VGLabelPriority priority;
  };

struct VGEntryCaption
  {
   string label;
   color shade;
   int width;
   ENUM_LINE_STYLE style;
   VGLabelPriority priority;
  };

void VGProjectFrozenEntryCaption(const VGBasketView &basket,const int pivot,VGEntryCaption &out)
  {
   out.label=""; out.shade=VG_MUTED; out.width=1; out.style=STYLE_DOT;
   out.priority=VG_LABEL_NEUTRAL;
   for(int level=1;level<=basket.plan.depth;level++)
     {
      if(VGLevelIndex(basket.plan,level)!=pivot) continue;
      const string entry="E"+IntegerToString(level);
      const int bit=1<<(level-1);
      const bool selected=VGLevelSelected(basket.plan,level);
      if(selected) out.priority=VG_LABEL_SELECTED_ENTRY;
      if(!selected) out.label=entry+" excluded";
      else if((basket.filled_mask&bit)!=0)
        {
         out.label=entry+" filled";
         out.shade=basket.plan.direction==VG_BUY ? VG_BUY_COLOR : (basket.plan.direction==VG_SELL ? VG_SELL_COLOR : VG_MUTED);
         out.width=2; out.style=STYLE_SOLID;
        }
      else if(level<basket.deepest) out.label=entry+" retired";
      else if((basket.missed_mask&bit)!=0)
        { out.label=entry+" missed"; out.shade=VG_HIGHLIGHT; out.style=STYLE_DASH; }
      else { out.label=entry+" ready"; out.shade=VG_INFO; out.style=STYLE_DASH; }
     }
  }

string VGDashboardProfileValue(const VGProfileView &profile)
  {
   return profile.name+"  "+VGDashboardTimeframes(profile.macro_tf,profile.pivot_tf,profile.micro_tf);
  }

class CVGDashboard
  {
private:
   bool m_enabled,m_tester,m_minimized,m_dirty,m_details;
   int m_panel_page,m_panel_pages;
   int m_panel_height,m_row_step,m_row_font,m_panel_width,m_price_column;
   int m_requested_width,m_requested_height,m_price_count,m_drawn_prices;
   VGPanelLayout m_panel;
   bool m_price_list;
   bool m_left_down,m_drag_scroll,m_moved;
   int m_gesture,m_down_x,m_down_y,m_start_x,m_start_y,m_start_width,m_start_height;
   VGPriceCaption m_prices[2*VG_MAX_PIVOTS+8];
   string m_prefix,m_pref;
   int m_x,m_y,m_digits,m_segment,m_freeze_id;
   ulong m_last_refresh;
   datetime m_last_minute,m_macro_anchor,m_micro_anchor,m_freeze_start;
   double m_macro,m_micro,m_upper,m_lower;
   bool m_previous_macro,m_previous_micro,m_freezing;
   VGObjectCache m_cache[];
   ENUM_CHART_PROPERTY_INTEGER m_style_props[15];
   long m_style_old[15],m_style_new[15];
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
            const color bg,const color border,const bool drag=false)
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
      XY(i,x,y); Size(i,w,h); Shade(i,border);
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

   int TextWidth(const string value,const int font)
     {
      uint w=0,h=0;
      if(TextSetFont("Trebuchet MS",-font*10) && TextGetSize(value,w,h)) return (int)w;
      return StringLen(value)*(font+1);
     }

   int FittingPrefix(const string value,const int pixels,const int font)
     {
      int low=0,high=StringLen(value);
      while(low<high)
        {
         const int mid=(low+high+1)/2;
         if(TextWidth(StringSubstr(value,0,mid),font)<=pixels) low=mid;
         else high=mid-1;
        }
      return low;
     }

   string Fit(const string value,const int pixels,const int font)
     {
      if(TextWidth(value,font)<=pixels) return value;
      return StringSubstr(value,0,FittingPrefix(value,pixels-TextWidth("...",font),font))+"...";
     }

   void PaintRow(const int row,const VGPanelRow &data)
     {
      const string r=IntegerToString(row);
      const int y=m_y+30+row*m_row_step;
      const int column=(m_price_list ? m_panel_width-m_price_column : MathMin(155,m_panel_width*39/100));
      Label("row_l"+r,m_x+10,y,Fit(data.label,(data.heading ? m_panel_width : column)-16,m_row_font),
            data.heading ? VG_UI_SECTION : VG_UI_LABEL,m_row_font);
      if(data.heading) DeleteKey("row_v"+r);
      else Label("row_v"+r,m_x+column,y,Fit(data.value,m_panel_width-column-6,m_row_font),data.shade,m_row_font);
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
      int confirmed=basket.protection.confirmed;
      if(!basket.trailing_armed)
        {
         confirmed=0;
         for(int i=0;i<basket.protection.members && i<VG_MAX_MEMBERS;i++)
            if(VGValidNumber(basket.protection.server_stops[i]) && basket.protection.server_stops[i]!=0.0) confirmed++;
        }
      return VGDashboardSync(confirmed,basket.protection.members,basket.trailing_armed);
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
      const string current_profile=VGDashboardProfileValue(basket.current_profile);
      const string frozen_profile=basket.active ? VGDashboardProfileValue(basket.frozen_profile) : "";
      if(m_details)
        {
         Section(rows,n,"MARKET / DIAGNOSTICS");
         AddRow(rows,n,"Mode",account+" / HEDGING");
         AddRow(rows,n,"Current profile",current_profile);
         AddRow(rows,n,"Macro / regime",DirectionName(direction)+" / "+regime_name,regime_color);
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
            AddRow(rows,n,"Frozen profile",frozen_profile);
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
              }
            if(adaptive)
              {
               AddRow(rows,n,VGDashboardTrailingLabel(),VGDashboardTrailingState(basket.trailing_armed));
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
      if(basket.active) AddRow(rows,n,"Frozen profile",frozen_profile);
      if(current_profile!=frozen_profile) AddRow(rows,n,"Current profile",current_profile);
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
      if(adaptive)
        {
         AddRow(rows,n,VGDashboardTrailingLabel(),VGDashboardTrailingState(basket.trailing_armed),
                basket.trailing_armed ? VG_UI_POSITIVE : VG_UI_LABEL);
         AddRow(rows,n,"Broker SL sync",SyncText(basket));
         if(basket.profit_active)
            AddRow(rows,n,"Broker lock est.",Money(basket.protection.broker_net));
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

   string DirectionName(const VG_DIRECTION direction)
     { return direction==VG_BUY ? "BUY" : (direction==VG_SELL ? "SELL" : "NEUTRAL"); }

   void Horizontal(const string key,const double price,const string label,const datetime time,
                   const color shade,const int width,const ENUM_LINE_STYLE style,const bool show=true,
                   const VGLabelPriority priority=VG_LABEL_NEUTRAL)
     {
      if(!VGValidNumber(price)) { DeleteKey(key); DeleteKey(key+"_txt"); return; }
      const int i=Find(key,OBJ_HLINE);
      if(Ensure(i,time,price))
        { Move(i,time,price); Shade(i,shade); LineStyle(i,width,style); }
      if(m_price_count>=ArraySize(m_prices) || label=="") return;
      m_prices[m_price_count].price=price;
      m_prices[m_price_count].caption=label;
      m_prices[m_price_count].shade=shade;
      m_prices[m_price_count].priority=priority;
      m_prices[m_price_count++].show=show;
     }

   void PaintPriceLabels(const int chart_w,const int chart_h)
     {
      const double low=ChartGetDouble(0,CHART_PRICE_MIN,0),high=ChartGetDouble(0,CHART_PRICE_MAX,0);
      VGLabelAnchor anchors[];
      int label_w=1,label_h=16;
      if(ArrayResize(anchors,m_price_count)!=m_price_count) return;
      TextSetFont("Trebuchet MS",-80);
      for(int i=0;i<m_price_count;i++)
        {
         anchors[i].y=-1;
         if(!m_prices[i].show || high<=low || m_prices[i].price<low || m_prices[i].price>high) continue;
         anchors[i].y=(int)MathRound((high-m_prices[i].price)/(high-low)*(chart_h-1));
         anchors[i].priority=m_prices[i].priority;
         const string text=m_prices[i].caption+"  "+Price(m_prices[i].price);
         uint w=0,h=0;
         if(TextGetSize(text,w,h)) { label_w=MathMax(label_w,(int)w+2); label_h=MathMax(label_h,(int)h+2); }
         else label_w=MathMax(label_w,StringLen(text)*9);
        }
      VGLabelPosition placed[];
      VGPlacePriceLabels(chart_w,chart_h,m_panel,anchors,label_w,label_h,placed);
      int drawn=0;
      for(int i=0;i<ArraySize(placed);i++)
        {
         if(!placed[i].visible) continue;
         Label("price_txt"+IntegerToString(drawn++),placed[i].x,placed[i].y,
               m_prices[i].caption+"  "+Price(m_prices[i].price),m_prices[i].shade,8);
        }
      for(int i=drawn;i<m_drawn_prices;i++) DeleteKey("price_txt"+IntegerToString(i));
      m_drawn_prices=drawn;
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
      if(m_style_count>=ArraySize(m_style_props)) return;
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

   void SavePreferences()
     {
      if(m_tester) return;
      GlobalVariableSet(m_pref+".x",(double)m_x);
      GlobalVariableSet(m_pref+".y",(double)m_y);
      GlobalVariableSet(m_pref+".min",m_minimized ? 1.0 : 0.0);
      GlobalVariableSet(m_pref+".w",(double)m_requested_width);
      GlobalVariableSet(m_pref+".h",(double)m_requested_height);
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
      m_requested_width=0; m_requested_height=0; m_price_count=0; m_drawn_prices=0; m_price_list=false;
      m_gesture=0; m_left_down=false; m_drag_scroll=false; m_moved=false;
      if(!m_tester)
        {
         if(GlobalVariableCheck(m_pref+".w")) m_requested_width=(int)GlobalVariableGet(m_pref+".w");
         if(GlobalVariableCheck(m_pref+".h")) m_requested_height=(int)GlobalVariableGet(m_pref+".h");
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
      if(!m_tester) Style(CHART_EVENT_MOUSE_MOVE,true);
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
      if(m_tester) PollButtons();
      m_have_view=true; m_view_time=now; m_view_macro=macro; m_view_micro=micro;
      m_view_ladder=ladder; m_view_basket=basket; m_view_direction=direction;
      m_view_regime=regime; m_view_regime_name=regime_name;
      m_view_deviation=deviation; m_view_signal=signal_status;
      const datetime minute=VGAnchor(now,PERIOD_M1);
      VWAPLines(minute,macro,micro,deviation);
      m_price_count=0;
      Horizontal("macro_now",macro.valid ? macro.value : EMPTY_VALUE,
                 "VWAP "+StringSubstr(EnumToString(basket.current_profile.macro_tf),7),minute,VG_INFO,1,STYLE_DOT);
      Horizontal("micro_now",micro.valid ? micro.value : EMPTY_VALUE,
                 "VWAP "+StringSubstr(EnumToString(basket.current_profile.pivot_tf),7),minute,VG_ACCENT,1,STYLE_DOT);
      Horizontal("upper_now",micro.valid ? micro.value+deviation*micro.sigma : EMPTY_VALUE,"Upper band",minute,VG_MUTED,1,STYLE_DOT,m_details);
      Horizontal("lower_now",micro.valid ? micro.value-deviation*micro.sigma : EMPTY_VALUE,"Lower band",minute,VG_MUTED,1,STYLE_DOT,m_details);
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
            Horizontal("current"+k,ladder.prices[i],"Current "+current,minute,VG_MUTED,1,STYLE_DOT,!basket.active || m_details);
           }
         else { DeleteKey("current"+k); DeleteKey("current"+k+"_txt"); }
         if(basket.active && i<basket.plan.ladder.count)
           {
            string semantic="";
            if(basket.planning_policy==ADAPTIVE_17 && i<basket.extended.count)
               for(int slot=0;slot<VG_EXTENDED_SLOTS;slot++)
                  if(basket.extended.slot_index[slot]==i) semantic+=(semantic=="" ? "" : "/")+VGExtendedLabel(slot);
            // The dedicated invalidation overlay already renders this exact price.
            if(i==basket.plan.invalidation_index && basket.invalidation_valid)
              {
               invalid_label=(same ? "Current/frozen " : "Frozen ")+(semantic!="" ? semantic : "P"+IntegerToString(i+1))+" invalidation";
               DeleteKey("frozen"+k); DeleteKey("frozen"+k+"_txt"); continue;
              }
            VGEntryCaption entry;
            VGProjectFrozenEntryCaption(basket,i,entry);
            const bool show=m_details || (entry.label!="" && StringFind(entry.label,"excluded")<0 && StringFind(entry.label,"retired")<0);
            const string label=(same ? "Current/frozen " : "Frozen ")+(semantic!="" ? semantic : "P"+IntegerToString(i+1))+
                               (entry.label=="" ? "" : " "+entry.label);
            Horizontal("frozen"+k,basket.plan.ladder.prices[i],label,minute,entry.shade,entry.width,entry.style,show,entry.priority);
           }
         else { DeleteKey("frozen"+k); DeleteKey("frozen"+k+"_txt"); }
        }
      Horizontal("be",basket.be_valid ? basket.be : EMPTY_VALUE,"BE "+Money(basket.be_net),minute,VG_HIGHLIGHT,1,STYLE_DOT,m_details);
      const bool adaptive=(basket.exit_policy==ADAPTIVE);
      const VGLabelPriority exit_priority=adaptive ? VG_LABEL_PROTECTION : VG_LABEL_NEUTRAL;
      Horizontal("tp",basket.tp_valid ? basket.tp : EMPTY_VALUE,adaptive ? "Activation" : "TP",
                 minute,VG_BUY_COLOR,2,STYLE_SOLID,true,exit_priority);
      Horizontal("trail",basket.trail_valid ? basket.trail : EMPTY_VALUE,adaptive ? "Group stop" : "Trail",
                 minute,VG_ACCENT,3,STYLE_SOLID,true,exit_priority);
      Horizontal("invalid",basket.invalidation_valid ? basket.invalidation : EMPTY_VALUE,invalid_label,
                 minute,VG_SELL_COLOR,3,STYLE_SOLID,true,VG_LABEL_PROTECTION);

      PaintPanel();
     }

private:
   int PriceListRows(VGPanelRow &rows[],const int width,const int font)
     {
      int count=0;
      m_price_column=24;
      for(int i=0;i<m_price_count;i++)
         m_price_column=MathMax(m_price_column,TextWidth(Price(m_prices[i].price),font)+8);
      const int pixels=MathMax(1,width-m_price_column-16);
      for(int i=0;i<m_price_count;i++)
        {
         string caption=m_prices[i].caption;
         bool first=true;
         while(StringLen(caption)>0)
           {
            if(count>=ArraySize(rows) && ArrayResize(rows,count+1,32)<=count) return count;
            const int take=MathMax(1,FittingPrefix(caption,pixels,font));
            AddRow(rows,count,StringSubstr(caption,0,take),first ? Price(m_prices[i].price) : "",m_prices[i].shade);
            caption=StringSubstr(caption,take); first=false;
           }
        }
      if(count==0) Section(rows,count,"No price references");
      return count;
     }

   void PaintResizeGrip()
     {
      const int right=m_x+m_panel_width,bottom=m_y+m_panel_height;
      for(int i=0;i<3;i++)
        {
         const string key="grip"+IntegerToString(i);
         if(m_minimized) { DeleteKey(key); continue; }
         const int width=5+4*i;
         Box(key,right-4-width,bottom-14+4*i,width,2,VG_UI_SECTION,VG_UI_SECTION);
        }
     }

   void PaintPanel()
     {
      if(!m_have_view) return;
      const int chart_w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
      const int chart_h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
      if(chart_w<=0 || chart_h<=0) return;
      VGPanelRow rows[];
      if(ArrayResize(rows,VG_PANEL_MAX_ROWS)!=VG_PANEL_MAX_ROWS) return;
      int count=0;
      if(m_price_list)
        {
         VGResolvePanel(chart_w,chart_h,m_x,m_y,m_requested_width,m_requested_height,1,false,m_panel);
         count=PriceListRows(rows,m_panel.width,m_panel.row_step<17 ? 8 : 9);
        }
      else count=BuildPanelRows(rows,m_view_macro,m_view_micro,m_view_basket,m_view_direction,m_view_regime,m_view_regime_name);
      VGResolvePanel(chart_w,chart_h,m_x,m_y,m_requested_width,m_requested_height,count,m_minimized,m_panel);
      m_x=m_panel.x; m_y=m_panel.y; m_panel_width=m_panel.width; m_panel_height=m_panel.height;
      m_row_step=m_panel.row_step; m_row_font=(m_row_step<17 ? 8 : 9);
      const int capacity=MathMin(m_panel.capacity,VG_PANEL_MAX_ROWS);
      m_panel_pages=(int)MathMax(1,(count+capacity-1)/capacity);
      m_panel_page=(int)MathMin(m_panel_page,m_panel_pages-1);
      const int first=m_panel_page*capacity;
      count=(int)MathMin(count-first,capacity);
      Box("panel",m_x,m_y,m_panel_width,PanelHeight(),VG_UI_SURFACE,VG_UI_BORDER);
      Box("header",m_x+1,m_y+1,m_panel_width-2,23,VG_UI_HEADER,VG_UI_BORDER);
      Label("title",m_x+10,m_y+5,(m_panel_width<345 ? "VG v0.6.0" : "VWAP GRID  |  v0.6.0"),VG_UI_SECTION,10);
      PanelButton("toggle",m_panel_width-26,22,m_minimized ? "+" : "-");
      if(m_minimized)
        {
         DeleteKey("details"); DeleteKey("refs"); DeleteKey("page");
         for(int i=0;i<VG_PANEL_MAX_ROWS;i++)
           { DeleteKey("row_l"+IntegerToString(i)); DeleteKey("row_v"+IntegerToString(i)); }
         DeleteKey("status"); DeleteKey("signal");
        }
      else
        {
         PanelButton("details",m_panel_width-67,39,m_details && !m_price_list ? "Main" : "Info");
         PanelButton("refs",m_panel_width-111,42,m_price_list ? "Back" : "Lines");
         if(m_panel_pages>1) PanelButton("page",m_panel_width-153,40,IntegerToString(m_panel_page+1)+"/"+IntegerToString(m_panel_pages));
         else DeleteKey("page");
         for(int i=0;i<count;i++) PaintRow(i,rows[first+i]);
         for(int i=count;i<VG_PANEL_MAX_ROWS;i++)
           { DeleteKey("row_l"+IntegerToString(i)); DeleteKey("row_v"+IntegerToString(i)); }
         const bool urgent=m_view_basket.status_urgent;
         const string status=m_view_basket.status;
         const int footer=m_y+m_panel_height-35;
         Label("status",m_x+10,footer,Fit(status,m_panel_width-34,9),urgent ? VG_UI_WARNING : VG_UI_SECTION,9);
         Label("signal",m_x+10,footer+15,Fit(m_view_signal,m_panel_width-34,8),VG_UI_LABEL,8);
        }
      PaintResizeGrip();
      PaintPriceLabels(chart_w,chart_h);
      if(m_dirty) { ChartRedraw(); m_dirty=false; }
     }

   bool ButtonAction(const string key)
     {
      if(key=="toggle") { m_minimized=!m_minimized; SavePreferences(); }
      else if(m_minimized) return false;
      else if(key=="details")
        { m_details=m_price_list || !m_details; m_price_list=false; m_panel_page=0; }
      else if(key=="refs") { m_price_list=!m_price_list; m_panel_page=0; }
      else if(key=="page" && m_panel_pages>1) m_panel_page=(m_panel_page+1)%m_panel_pages;
      else return false;
      ObjectSetInteger(0,Name(key),OBJPROP_STATE,false);
      return true;
     }

   void PollButtons()
     {
      // Visual Tester omits chart events but retains native button state.
      if(!m_have_view) return;
      const string keys[4]={"toggle","details","refs","page"};
      for(int i=0;i<4;i++)
        {
         if((i>0 && m_minimized) || (i==3 && m_panel_pages<=1)) continue;
         if(ObjectGetInteger(0,Name(keys[i]),OBJPROP_STATE)) { ButtonAction(keys[i]); break; }
        }
     }

   bool HeaderButtonAt(const int x,const int y)
     {
      if(y<3 || y>=22) return false;
      const int right=m_panel_width-x;
      return (right>4 && right<=26) || (!m_minimized && ((right>28 && right<=67) ||
             (right>69 && right<=111) || (m_panel_pages>1 && right>113 && right<=153)));
     }

   void EndGesture()
     {
      if(m_gesture==0) return;
      if(m_drag_scroll) ChartSetInteger(0,CHART_MOUSE_SCROLL,true);
      m_gesture=0; m_drag_scroll=false;
      if(m_moved) SavePreferences();
     }

   void Pointer(const int x,const int y,const bool down)
     {
      if(down && !m_left_down)
        {
         m_moved=false;
         const int local_x=x-m_x,local_y=y-m_y;
         if(local_x>=0 && local_y>=0 && local_x<m_panel_width && local_y<PanelHeight())
           {
            if(!m_minimized && local_x>=m_panel_width-22 && local_y>=m_panel_height-22) m_gesture=2;
            else if(local_y<25 && !HeaderButtonAt(local_x,local_y)) m_gesture=1;
           }
         if(m_gesture!=0)
           {
            m_down_x=x; m_down_y=y; m_start_x=m_x; m_start_y=m_y;
            m_start_width=m_panel_width; m_start_height=m_panel_height;
            m_drag_scroll=ChartGetInteger(0,CHART_MOUSE_SCROLL)!=0;
            if(m_drag_scroll) ChartSetInteger(0,CHART_MOUSE_SCROLL,false);
           }
        }
      m_left_down=down;
      if(m_gesture==0) return;
      const int dx=x-m_down_x,dy=y-m_down_y;
      if(dx!=0 || dy!=0 || m_moved)
        {
         m_moved=true;
         if(m_gesture==1) { m_x=m_start_x+dx; m_y=m_start_y+dy; }
         else
           {
            const int w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS)-m_start_x;
            const int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0)-m_start_y;
            m_requested_width=MathMax(1,MathMin(w,m_start_width+dx));
            m_requested_height=MathMax(1,MathMin(h,m_start_height+dy));
           }
         PaintPanel();
        }
      if(!down) EndGesture();
     }

public:
   void Event(const int id,const long x,const double y,const string object)
     {
      if(!m_enabled || !m_have_view) return;
      if(id==CHARTEVENT_MOUSE_MOVE)
         Pointer((int)x,(int)y,(StringToInteger(object)&1)!=0);
      else if(id==CHARTEVENT_CHART_CHANGE) PaintPanel();
      else if(id==CHARTEVENT_OBJECT_CLICK && !m_moved && StringFind(object,m_prefix)==0 &&
              ButtonAction(StringSubstr(object,StringLen(m_prefix))))
        {
         // A view toggle can change which cached references carry a caption.
         Render(m_view_time,m_view_macro,m_view_micro,m_view_ladder,m_view_basket,
                m_view_direction,m_view_regime,m_view_regime_name,m_view_deviation,m_view_signal);
        }
     }

   void Shutdown()
     {
      if(!m_enabled) return;
      EndGesture();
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
