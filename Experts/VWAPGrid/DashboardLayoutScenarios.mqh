#include "DashboardLayout.mqh"

void DashboardLayoutScenarios()
  {
   VGPanelLayout phone,tablet,desktop,p,q;
   VGResolvePanel(375,500,12,24,0,0,9,false,phone);
   VGResolvePanel(768,500,12,24,0,0,9,false,tablet);
   VGResolvePanel(1440,500,12,24,0,0,9,false,desktop);
   Check(phone.width+phone.x<=375 && phone.width<tablet.width && tablet.width<desktop.width,
         "Dashboard default width responds to 375, 768 and 1440 pixel charts");

   VGResolvePanel(768,500,20,20,420,220,24,false,p);
   VGResolvePanel(768,500,20,20,470,220,24,false,q);
   Check(p.width==420 && q.width==470 && p.height==220 && q.height==220,
         "Horizontal grip movement resizes only the panel width");
   VGResolvePanel(768,500,20,20,420,280,24,false,q);
   Check(q.width==420 && q.height==280 && q.capacity>p.capacity && p.capacity<24,
         "Vertical grip movement increases visible page capacity at fixed width");

   VGResolvePanel(768,500,900,700,400,180,24,false,p);
   Check(p.x==368 && p.y==320 && p.width==400 && p.height==180,
         "Dragged panel stops at the chart edge with its selected dimensions");
   VGResolvePanel(375,240,-80,-70,900,800,24,false,p);
   Check(p.x==0 && p.y==0 && p.width==375 && p.height==240 && p.capacity>=1,
         "Oversized restored panel and negative origins fit the current chart");

   int anchors[3]={109,108,109};
   VGLabelPosition labels[];
   VGResolvePanel(768,500,0,0,300,200,6,false,p);
   VGPlacePriceLabels(768,500,p,anchors,100,16,labels);
   Check(ArraySize(labels)==3 && labels[0].visible && labels[1].visible && labels[2].visible &&
         labels[1].y+16<=labels[0].y && labels[0].y+16<=labels[2].y,
         "Near and equal reference labels occupy separate rows in stable price order");
   int edge[1]={239};
   VGResolvePanel(375,240,0,80,375,160,6,false,p);
   VGPlacePriceLabels(375,240,p,edge,100,16,labels);
   Check(ArraySize(labels)==1 && labels[0].visible && labels[0].x>=0 && labels[0].x+100<=375 &&
         labels[0].y>=0 && labels[0].y+16<=80,
         "Price label clears the full-width panel and stays inside the viewport");

   Check(VGDashboardTimeframes(PERIOD_D1,PERIOD_H4,PERIOD_M15)=="D1/H4/M15" &&
         VGDashboardTimeframes(PERIOD_H8,PERIOD_H1,PERIOD_M3)=="H8/H1/M3" &&
         VGDashboardTimeframes(PERIOD_W1,PERIOD_H2,PERIOD_M2)=="W1/H2/M2",
         "Dashboard shows compact resolved preset and custom timeframes");
   Check(VGDashboardTrailingLabel()=="Trailing" && VGDashboardTrailingState(false)=="WAITING" &&
         VGDashboardSync(0,2,false)=="0/2 confirmed",
         "Waiting adaptive trailing is distinct from observed broker SL synchronization");
  }
