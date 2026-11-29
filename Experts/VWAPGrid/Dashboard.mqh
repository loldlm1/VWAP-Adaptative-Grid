#ifndef VWAP_GRID_DASHBOARD_MQH
#define VWAP_GRID_DASHBOARD_MQH
#include "BasketEngine.mqh"
#include "MarketRegime.mqh"

#define VG_VISUAL_SEGMENTS 360
#define VG_FREEZE_BOXES 64

const color VG_BACKGROUND=C'44,45,50';
const color VG_PANEL=C'31,33,38';
const color VG_ACCENT=C'38,166,154';
const color VG_BUY_COLOR=C'32,178,170';
const color VG_SELL_COLOR=C'239,83,80';
const color VG_INFO=C'156,186,240';
const color VG_HIGHLIGHT=C'255,215,49';
const color VG_TEXT=C'225,232,241';
const color VG_MUTED=C'117,128,143';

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
   bool m_enabled,m_tester,m_minimized,m_dirty;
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
      ObjectSetInteger(0,n,OBJPROP_BACK,false);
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
      XY(i,x,y); Size(i,w,h); Shade(i,VG_ACCENT);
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

   void ToggleButton()
     {
      const int i=Find("toggle",OBJ_BUTTON);
      if(i<0) return;
      const bool fresh=!m_cache[i].visible;
      if(!Ensure(i)) return;
      if(fresh)
        {
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_BGCOLOR,VG_BACKGROUND);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_BORDER_COLOR,VG_ACCENT);
         ObjectSetInteger(0,m_cache[i].name,OBJPROP_ZORDER,3);
        }
      XY(i,m_x+324,m_y+3); Size(i,22,19);
      Font(i,10); Shade(i,VG_TEXT); Text(i,m_minimized ? "+" : "-");
     }

   void Row(const int row,const string label,const string value,const color shade)
     {
      const string r=IntegerToString(row);
      Label("row_l"+r,m_x+10,m_y+32+row*19,label,VG_INFO);
      Label("row_v"+r,m_x+144,m_y+32+row*19,value,shade);
     }

   void Row(const int row,const string label,const string value)
     {
      Row(row,label,value,VG_TEXT);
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
      const int j=Find(key+"_txt",OBJ_TEXT);
      if(j<0) return;
      const bool fresh=!m_cache[j].visible;
      if(!Ensure(j,time,price)) return;
      if(fresh) ObjectSetInteger(0,m_cache[j].name,OBJPROP_ANCHOR,ANCHOR_LEFT_LOWER);
      Move(j,time,price); Font(j,9); Shade(j,shade); Text(j,label);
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
      const int base=(m_have_view && m_view_basket.exit_policy==ADAPTIVE ? 406 : 292);
      return base+(m_have_view && m_view_basket.planning_policy==RISK_NORMALIZED ? 152 : 19);
     }

   void Clamp()
     {
      const int w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
      const int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
      m_x=(int)MathMax(0,MathMin(m_x,MathMax(0,w-350)));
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
      m_x=12; m_y=24; m_minimized=false;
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
      Horizontal("macro_now",macro.valid ? macro.value : EMPTY_VALUE,"Macro VWAP",minute,VG_INFO,1,STYLE_DOT);
      Horizontal("micro_now",micro.valid ? micro.value : EMPTY_VALUE,"Micro VWAP",minute,VG_ACCENT,1,STYLE_DOT);
      Horizontal("upper_now",micro.valid ? micro.value+deviation*micro.sigma : EMPTY_VALUE,"Upper",minute,VG_MUTED,1,STYLE_DOT);
      Horizontal("lower_now",micro.valid ? micro.value-deviation*micro.sigma : EMPTY_VALUE,"Lower",minute,VG_MUTED,1,STYLE_DOT);
      Freeze(now,regime_name=="FREEZE");
      // Current and frozen structure are independently owned; do not draw a
      // second identical ladder when a basket still uses the current period.
      const bool same=basket.active && VGSameLadder(ladder,basket.plan.ladder);
      for(int i=0;i<VG_MAX_PIVOTS;i++)
        {
         const string k=IntegerToString(i);
         if(i<ladder.count && !same)
            Horizontal("current"+k,ladder.prices[i],"P"+IntegerToString(i+1),minute,VG_MUTED,1,STYLE_DOT);
         else { DeleteKey("current"+k); DeleteKey("current"+k+"_txt"); }
         if(basket.active && i<basket.plan.ladder.count)
           {
            string label="Frozen P"+IntegerToString(i+1);
            color shade=VG_INFO;
            for(int level=1;level<=basket.plan.depth;level++)
               if(VGLevelIndex(basket.plan,level)==i)
                 {
                  label="L"+IntegerToString(level);
                  const int bit=1<<(level-1);
                  if((basket.filled_mask&bit)!=0) { label+=" FILLED"; shade=DirectionColor(basket.plan.direction); }
                  else if(level<basket.deepest) { label+=" RETIRED"; shade=VG_MUTED; }
                  else if((basket.missed_mask&bit)!=0 || level<=basket.depth) { label+=" MISSED"; shade=VG_HIGHLIGHT; }
                  else label+=" READY";
                 }
            if(i==basket.plan.invalidation_index) label="Frozen boundary";
            Horizontal("frozen"+k,basket.plan.ladder.prices[i],label,minute,shade,1,STYLE_DASH);
           }
         else { DeleteKey("frozen"+k); DeleteKey("frozen"+k+"_txt"); }
        }
      const string estimate=(basket.cost_known ? " est. " : " provisional ");
      Horizontal("be",basket.be_valid ? basket.be : EMPTY_VALUE,"BE"+estimate+Money(basket.be_net),minute,VG_HIGHLIGHT,2,STYLE_SOLID);
      const bool adaptive=(basket.exit_policy==ADAPTIVE);
      Horizontal("tp",basket.tp_valid ? basket.tp : EMPTY_VALUE,
                 (adaptive ? "ACTIVATION TARGET" : "TP")+estimate+Money(basket.tp_net),minute,VG_BUY_COLOR,3,STYLE_SOLID);
      Horizontal("trail",basket.trail_valid ? basket.trail : EMPTY_VALUE,
                 (adaptive ? "GROUP LOCK" : "TRAIL")+estimate+
                 Money(adaptive ? basket.protection.group_net : basket.trail_net),minute,VG_ACCENT,3,STYLE_SOLID);
      Horizontal("invalid",basket.invalidation_valid ? basket.invalidation : EMPTY_VALUE,"INVALID"+estimate+Money(basket.invalidation_net),minute,VG_SELL_COLOR,3,STYLE_SOLID);

      Clamp();
      Box("panel",m_x,m_y,350,PanelHeight(),VG_PANEL);
      Box("header",m_x+1,m_y+1,320,23,VG_BACKGROUND,true);
      Label("title",m_x+10,m_y+5,"VWAP ADAPTIVE GRID  |  v0.3.0",VG_ACCENT,10);
      ToggleButton();
      if(m_minimized)
        {
         for(int i=0;i<26;i++)
           { DeleteKey("row_l"+IntegerToString(i)); DeleteKey("row_v"+IntegerToString(i)); }
         DeleteKey("status"); DeleteKey("signal");
        }
      else
        {
         const string account=MQLInfoInteger(MQL_TESTER) ? "TESTER" :
            (AccountInfoInteger(ACCOUNT_TRADE_MODE)==ACCOUNT_TRADE_MODE_DEMO ? "DEMO" : "REAL");
         Row(0,"Mode",account+" / HEDGING",VG_INFO);
         Row(1,"Macro direction",DirectionName(direction),DirectionColor(direction));
         Row(2,"Regime",regime_name,regime_name=="FREEZE" ? VG_SELL_COLOR : (regime_name=="NORMAL" ? VG_BUY_COLOR : VG_HIGHLIGHT));
         Row(3,"KER / BW / P80",regime.known ? DoubleToString(regime.adverse_ker,2)+" / "+DoubleToString(regime.expansion,5)+" / "+DoubleToString(regime.p80,5) : "n/a");
         Row(4,"Macro / Micro VWAP",Price(macro.valid ? macro.value : EMPTY_VALUE)+" / "+Price(micro.valid ? micro.value : EMPTY_VALUE));
         Row(5,"Depth / fills",basket.active ? IntegerToString(basket.depth)+"/"+IntegerToString(basket.plan.depth)+"  |  "+IntegerToString(basket.executed) : "-");
         Row(6,"Exposure",DoubleToString(basket.volume,2)+" lots");
         Row(7,"Floating / net",basket.net_known ? Money(basket.floating)+" / "+Money(basket.net) : "n/a",basket.net_known && basket.net<0.0 ? VG_SELL_COLOR : VG_BUY_COLOR);
         Row(8,adaptive ? "BE / Activation" : "BE / TP",Price(basket.be)+" / "+Price(basket.tp));
         Row(9,"Stop / invalidation",Price(basket.trail)+" / "+Price(basket.invalidation));
         Row(10,"Plan loss / margin",basket.active ? DoubleToString(basket.planned_loss,2)+" / "+DoubleToString(basket.planned_margin,2) : "-");
         Row(11,"Costs",basket.cost_known ? "ESTIMATED" : "PROVISIONAL",basket.cost_known ? VG_INFO : VG_HIGHLIGHT);
         if(adaptive)
           {
            const string phase=(basket.phase==VG_RECOVERY ? "RECOVERY REQUIRED" :
                 (basket.phase==VG_CLOSING ? "CLOSING" : (basket.profit_active ? "PROTECTION" :
                 (basket.active ? "ACCUMULATION" : "FLAT"))));
            Row(12,"Exit policy","ADAPTIVE / "+DoubleToString(basket.profit_lock_percent,1)+"%",VG_INFO);
            Row(13,"Phase",phase,basket.profit_active ? VG_HIGHLIGHT : VG_TEXT);
            Row(14,"Profit peak / target",Money(basket.protection.peak)+" / "+Money(basket.protection.desired),VG_HIGHLIGHT);
            Row(15,"Group lock est.",Money(basket.protection.group_net),VG_ACCENT);
            Row(16,"Broker SL est.",Money(basket.protection.broker_net),VG_INFO);
            Row(17,"Broker SL sync",basket.profit_active ?
                IntegerToString(basket.protection.confirmed)+"/"+IntegerToString(basket.protection.members)+" confirmed" : "-",
                basket.profit_active && basket.protection.confirmed<basket.protection.members ? VG_HIGHLIGHT : VG_TEXT);
           }
         const int risk_row=(adaptive ? 18 : 12);
         const bool normalized=(basket.planning_policy==RISK_NORMALIZED);
         Row(risk_row,"Planning policy",normalized ? "RISK_NORMALIZED" : "LEGACY_PLAN",VG_INFO);
         int rows=risk_row+1;
         if(normalized)
           {
            Row(rows++,"Initiation equity",Money(basket.initiation_equity));
            Row(rows++,"Budget / risk %",Money(basket.risk_budget)+" / "+DoubleToString(basket.risk_percent,2)+"%",VG_HIGHLIGHT);
            Row(rows++,"Structural / planned",basket.active && basket.structural_max>0 ? IntegerToString(basket.structural_max)+" / "+IntegerToString(basket.plan.depth) : "n/a");
            Row(rows++,"Actual risk est.",Money(basket.actual_risk),basket.risk_overrun ? VG_SELL_COLOR : VG_TEXT);
            Row(rows++,"Remaining plan est.",Money(basket.remaining_risk)+(basket.remaining_stale && VGValidNumber(basket.remaining_risk) ? " (last)" : ""));
            const double utilization=(VGValidNumber(basket.remaining_risk) && VGValidNumber(basket.risk_budget) && basket.risk_budget>0.0 ?
                  100.0*basket.remaining_risk/basket.risk_budget : EMPTY_VALUE);
            Row(rows++,"Plan utilization",VGValidNumber(utilization) ? DoubleToString(utilization,1)+"% (last)" : "n/a");
            Row(rows++,"Risk status",basket.risk_overrun ? "OVERRUN / ADDS BLOCKED" :
                 (VGValidNumber(basket.actual_risk) ? (basket.cost_known ? "ESTIMATED" : "PROVISIONAL") : "n/a"),
                 basket.risk_overrun ? VG_SELL_COLOR : VG_INFO);
           }
         for(int i=rows;i<26;i++)
            { DeleteKey("row_l"+IntegerToString(i)); DeleteKey("row_v"+IntegerToString(i)); }
         const int extra=(adaptive ? 114 : 0)+(normalized ? 152 : 19);
         Label("status",m_x+10,m_y+261+extra,Short(basket.risk_overrun ? "RISK OVERRUN - ADDITIONS BLOCKED" : basket.status,52),VG_ACCENT,9);
         Label("signal",m_x+10,m_y+275+extra,Short(signal_status,52),VG_MUTED,8);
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
