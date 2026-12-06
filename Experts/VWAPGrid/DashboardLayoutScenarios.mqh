#include "Dashboard.mqh"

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

   VGLabelAnchor anchors[3]={{109,VG_LABEL_NEUTRAL},{108,VG_LABEL_NEUTRAL},{109,VG_LABEL_NEUTRAL}};
   VGLabelPosition labels[];
   VGResolvePanel(768,500,0,0,300,200,6,false,p);
   VGPlacePriceLabels(768,500,p,anchors,100,16,labels);
   Check(ArraySize(labels)==3 && labels[0].visible && labels[1].visible && labels[2].visible &&
         labels[1].y+16<=labels[0].y && labels[0].y+16<=labels[2].y,
         "Near and equal reference labels occupy separate rows in stable price order");
   VGLabelAnchor edge[1]={{239,VG_LABEL_NEUTRAL}};
   VGResolvePanel(375,240,0,80,375,160,6,false,p);
   VGPlacePriceLabels(375,240,p,edge,100,16,labels);
   Check(ArraySize(labels)==1 && labels[0].visible && labels[0].x>=0 && labels[0].x+100<=375 &&
         labels[0].y>=0 && labels[0].y+16<=80,
         "Price label clears the full-width panel and stays inside the viewport");

   VGLabelAnchor crowded[7]={{6,VG_LABEL_NEUTRAL},{17,VG_LABEL_NEUTRAL},
      {41,VG_LABEL_PROTECTION},{41,VG_LABEL_SELECTED_ENTRY},{112,VG_LABEL_PROTECTION},
      {145,VG_LABEL_PROTECTION},{147,VG_LABEL_SELECTED_ENTRY}};
   VGResolvePanel(375,160,0,64,375,96,6,false,p);
   VGPlacePriceLabels(375,160,p,crowded,100,16,labels);
   Check(ArraySize(labels)==7 && !labels[0].visible && !labels[1].visible &&
         labels[2].visible && labels[2].y==0 && labels[3].visible && labels[3].y==16 &&
         labels[4].visible && labels[4].y==32 && labels[5].visible && labels[5].y==48 && !labels[6].visible,
         "Crowded chart keeps protection and selected entry captions in stable Y order");

   VGBasketView basket; ZeroMemory(basket);
   basket.active=true; basket.plan.direction=VG_BUY;
   basket.plan.ladder.count=7; basket.plan.start=5; basket.plan.depth=5;
   basket.plan.invalidation_index=0; basket.plan.selected_mask=31;
   basket.depth=5; basket.deepest=3; basket.filled_mask=5; basket.missed_mask=10;
   VGEntryCaption reached,missed,retired;
   VGProjectFrozenEntryCaption(basket,1,reached);
   VGProjectFrozenEntryCaption(basket,2,missed);
   VGProjectFrozenEntryCaption(basket,4,retired);
   Check(reached.label=="E5 ready" && reached.shade==VG_INFO && reached.style==STYLE_DASH &&
         missed.label=="E4 missed" && missed.shade==VG_HIGHLIGHT && missed.style==STYLE_DASH &&
         retired.label=="E2 retired" && retired.shade==VG_MUTED && retired.style==STYLE_DOT,
         "Reached-only frozen entry stays ready while missed and retired retain their distinct styles");

   Check(VGDashboardTimeframes(PERIOD_D1,PERIOD_H4,PERIOD_M15)=="D1/H4/M15" &&
         VGDashboardTimeframes(PERIOD_H8,PERIOD_H1,PERIOD_M3)=="H8/H1/M3" &&
         VGDashboardTimeframes(PERIOD_W1,PERIOD_H2,PERIOD_M2)=="W1/H2/M2",
         "Dashboard shows compact resolved preset and custom timeframes");

   VGConfig config; ZeroMemory(config);
   VGResolvePublicConfig(INTRADAY,ADAPTIVE_17,config);
   VGBasketRecord record; ZeroMemory(record);
   record.profile=SCALPER; record.macro_tf=PERIOD_H8; record.pivot_tf=PERIOD_H1; record.micro_tf=PERIOD_M3;
   VGProjectBasketProfiles(config,record,basket);
   Check(basket.current_profile.name=="INTRADAY" && basket.current_profile.macro_tf==PERIOD_D1 &&
         basket.current_profile.pivot_tf==PERIOD_H4 && basket.current_profile.micro_tf==PERIOD_M15 &&
         basket.frozen_profile.name=="SCALPER" && basket.frozen_profile.macro_tf==PERIOD_H8 &&
         basket.frozen_profile.pivot_tf==PERIOD_H1 && basket.frozen_profile.micro_tf==PERIOD_M3,
         "Dashboard projects current INTRADAY and frozen SCALPER with their own timeframes");
   record.profile=-1; record.macro_tf=PERIOD_W1; record.pivot_tf=PERIOD_H2; record.micro_tf=PERIOD_M2;
   VGProjectBasketProfiles(config,record,basket);
   Check(basket.current_profile.name=="INTRADAY" && basket.current_profile.macro_tf==PERIOD_D1 &&
         basket.frozen_profile.name=="LEGACY CUSTOM" && basket.frozen_profile.macro_tf==PERIOD_W1 &&
         basket.frozen_profile.pivot_tf==PERIOD_H2 && basket.frozen_profile.micro_tf==PERIOD_M2,
         "Dashboard projects migrated custom timeframes from the frozen basket");

   Check(VGDashboardTrailingLabel()=="Trailing" && VGDashboardTrailingState(false)=="WAITING" &&
         VGDashboardSync(0,2,false)=="0/2 confirmed",
         "Waiting adaptive trailing is distinct from observed broker SL synchronization");
  }
