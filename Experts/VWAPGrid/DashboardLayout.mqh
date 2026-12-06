#ifndef VWAP_GRID_DASHBOARD_LAYOUT_MQH
#define VWAP_GRID_DASHBOARD_LAYOUT_MQH

struct VGPanelLayout
  {
   int x,y,width,height,row_step,capacity;
  };

// Zero requested dimensions follow the viewport and current content.
void VGResolvePanel(const int chart_w,const int chart_h,const int x,const int y,
                    const int width,const int height,const int rows,const bool minimized,
                    VGPanelLayout &p)
  {
   const int available_w=MathMax(1,chart_w),available_h=MathMax(1,chart_h);
   const int responsive=MathMin(440,260+available_w/8);
   p.width=MathMin(available_w,MathMax(240,width>0 ? width : responsive));
   p.row_step=(p.width<330 ? 16 : 18);
   const int natural_height=66+MathMax(1,rows)*p.row_step;
   p.height=MathMin(available_h,MathMax(66+p.row_step,height>0 ? height : natural_height));
   p.capacity=MathMax(1,(p.height-66)/p.row_step);
   if(minimized) p.height=MathMin(25,available_h);
   p.x=MathMax(0,MathMin(x,available_w-p.width));
   p.y=MathMax(0,MathMin(y,available_h-p.height));
  }

struct VGLabelPosition { int x,y; bool visible; };

enum VGLabelPriority { VG_LABEL_NEUTRAL, VG_LABEL_SELECTED_ENTRY, VG_LABEL_PROTECTION };

struct VGLabelAnchor
  {
   int y;
   VGLabelPriority priority;
  };

// Keep the highest-priority captions that fit, then place them in stable Y order.
// The panel's price list remains available even when the chart is full.
void VGPlacePriceLabels(const int chart_w,const int chart_h,const VGPanelLayout &panel,
                        const VGLabelAnchor &anchors[],const int label_w,const int label_h,
                        VGLabelPosition &placed[])
  {
   const int n=ArraySize(anchors);
   if(ArrayResize(placed,n)!=n) return;
   for(int i=0;i<n;i++) placed[i].visible=false;
   if(n==0 || label_w<=0 || label_h<=0 || label_w+4>chart_w || label_h>chart_h) return;
   const int right=chart_w-panel.x-panel.width;
   const int x=(right>=label_w+4 || right>=panel.x) ? chart_w-label_w-2 : 2;
   const bool crosses=x<panel.x+panel.width+2 && x+label_w+2>panel.x;
   int slots[],order[];
   const int max_slots=chart_h/label_h;
   if(ArrayResize(slots,max_slots)!=max_slots || ArrayResize(order,n)!=n) return;
   int free_rows=0,visible=0;
   for(int y=0;y+label_h<=chart_h;y+=label_h)
      if(!crosses || y+label_h<=panel.y || y>=panel.y+panel.height)
         slots[free_rows++]=y;
   int remaining[3]={0,0,0};
   for(int i=0;i<n;i++)
     {
      if(anchors[i].y<0 || anchors[i].y>=chart_h) continue;
      int j=visible;
      while(j>0 && anchors[order[j-1]].y>anchors[i].y) { order[j]=order[j-1]; j--; }
      order[j]=i; visible++;
      remaining[anchors[i].priority]++;
     }
   int count=0;
   for(int priority=VG_LABEL_PROTECTION;priority>=VG_LABEL_NEUTRAL;priority--)
     {
      remaining[priority]=MathMin(remaining[priority],free_rows-count);
      count+=remaining[priority];
     }
   int next=0,drawn=0;
   for(int j=0;j<visible && drawn<count;j++)
     {
      const int i=order[j];
      const VGLabelPriority priority=anchors[i].priority;
      if(remaining[priority]==0) continue;
      remaining[priority]--;
      const int last=free_rows-(count-drawn);
      const int target=anchors[i].y-label_h/2;
      while(next<last && MathAbs(slots[next+1]-target)<MathAbs(slots[next]-target)) next++;
      placed[i].x=x; placed[i].y=slots[next++]; placed[i].visible=true;
      drawn++;
     }
  }

string VGDashboardTimeframes(const ENUM_TIMEFRAMES macro,const ENUM_TIMEFRAMES pivot,const ENUM_TIMEFRAMES micro)
  {
   return StringSubstr(EnumToString(macro),7)+"/"+StringSubstr(EnumToString(pivot),7)+"/"+
          StringSubstr(EnumToString(micro),7);
  }

string VGDashboardTrailingLabel() { return "Trailing"; }
string VGDashboardTrailingState(const bool armed) { return armed ? "ARMED" : "WAITING"; }
string VGDashboardSync(const int confirmed,const int members,const bool active)
  {
   if(members<=0) return "n/a";
   return IntegerToString(confirmed)+"/"+IntegerToString(members)+(active ? " at target" : " confirmed");
  }

#endif
