// Generated from tools/planner_oracle.py; independent synthetic reference.
// Included only by the existing Foundation runner, never by production.
#ifndef VG_PLANNER_ORACLE_VECTORS_MQH
#define VG_PLANNER_ORACLE_VECTORS_MQH
void PlannerOracleScenarios()
  {
   CVGTestPlanningMarket market;
   {
    // below_minimum_budget
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=0; c.cost=0; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=5; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=2; signal.pivot=100;
    ladder.prices[0]=80; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=90; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=100; ladder.buy_zone[2]=VG_DEEP;
    ladder.prices[3]=110; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=120; ladder.buy_zone[4]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,9,selected,frontier,report);
    Check(found==false && report.complete && report.expected==4 &&
          report.pruned==2 && report.evaluated==2 &&
          report.feasible==0 && report.unvisited==0 && ArraySize(frontier)==0,
          "Oracle below_minimum_budget: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,9,frontier,1,2,false,0,0,0,0,0,0,0,0,0),"Oracle below_minimum_budget: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,9,frontier,3,2,false,0,0,0,0,0,0,0,0,0),"Oracle below_minimum_budget: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,9,frontier,5,0,false,0,0,0,0,0,0,0,0,0),"Oracle below_minimum_budget: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,9,frontier,7,0,false,0,0,0,0,0,0,0,0,0),"Oracle below_minimum_budget: mask 7");
   }
   {
    // manual_two_level
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=0; c.cost=0; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=5; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=2; signal.pivot=100;
    ladder.prices[0]=80; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=90; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=100; ladder.buy_zone[2]=VG_DEEP;
    ladder.prices[3]=110; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=120; ladder.buy_zone[4]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,30,selected,frontier,report);
    Check(found==true && report.complete && report.expected==4 &&
          report.pruned==2 && report.evaluated==2 &&
          report.feasible==2 && report.unvisited==0 && ArraySize(frontier)==2 && VGPlanMask(selected.plan)==3,
          "Oracle manual_two_level: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,1,1,true,1,10,1,0.01,0,0.20000000000000001,0.1111111111111111,EMPTY_VALUE,0.01),"Oracle manual_two_level: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,3,1,true,2,30,2,0.02,2,1.2,0.66666666666666663,0.69314718055994529,0.01),"Oracle manual_two_level: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,5,0,false,0,0,0,0,0,0,0,0,0),"Oracle manual_two_level: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,7,0,false,0,0,0,0,0,0,0,0,0),"Oracle manual_two_level: mask 7");
   }
   {
    // mirror_sell
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=100; c.tick.ask=101; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=0; c.cost=0; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=5; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_SELL; signal.pivot_index=2; signal.pivot=100;
    ladder.prices[0]=80; ladder.sell_zone[0]=VG_DEEP;
    ladder.prices[1]=90; ladder.sell_zone[1]=VG_DEEP;
    ladder.prices[2]=100; ladder.sell_zone[2]=VG_DEEP;
    ladder.prices[3]=110; ladder.sell_zone[3]=VG_DEEP;
    ladder.prices[4]=120; ladder.sell_zone[4]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,30,selected,frontier,report);
    Check(found==true && report.complete && report.expected==4 &&
          report.pruned==2 && report.evaluated==2 &&
          report.feasible==2 && report.unvisited==0 && ArraySize(frontier)==2 && VGPlanMask(selected.plan)==3,
          "Oracle mirror_sell: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,1,1,true,1,10,1,0.01,0,0.20000000000000001,0.1111111111111111,EMPTY_VALUE,0.01),"Oracle mirror_sell: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,3,1,true,2,30,2,0.02,2,1.2,0.66666666666666663,0.69314718055994529,0.01),"Oracle mirror_sell: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,5,0,false,0,0,0,0,0,0,0,0,0),"Oracle mirror_sell: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,30,frontier,7,0,false,0,0,0,0,0,0,0,0,0),"Oracle mirror_sell: mask 7");
   }
   {
    // irregular_full
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=0; c.cost=0; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100;
    ladder.prices[0]=70; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=78; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=87; ladder.buy_zone[2]=VG_DEEP;
    ladder.prices[3]=94; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=100; ladder.buy_zone[4]=VG_DEEP;
    ladder.prices[5]=109; ladder.buy_zone[5]=VG_DEEP;
    ladder.prices[6]=122; ladder.buy_zone[6]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,95,selected,frontier,report);
    Check(found==true && report.complete && report.expected==16 &&
          report.pruned==8 && report.evaluated==8 &&
          report.feasible==8 && report.unvisited==0 && ArraySize(frontier)==7 && VGPlanMask(selected.plan)==9,
          "Oracle irregular_full: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,1,1,true,1,6,1,0.01,0,0.20000000000000001,0.20000000000000001,EMPTY_VALUE,0.01),"Oracle irregular_full: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,3,1,true,2,20,2,0.02,1.2,0.80000000000000004,0.66666666666666663,0.18232155679395459,0.01),"Oracle irregular_full: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,5,1,true,2,31,2,0.02,2.6000000000000001,1.6000000000000001,1,0.95551144502743635,0.01),"Oracle irregular_full: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,7,1,true,4,47,3,0.029999999999999999,2.6000000000000001,1.6000000000000001,1,0.33647223662121289,0.01),"Oracle irregular_full: mask 7");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,9,1,true,2,38,2,0.02,4.4000000000000004,2.3999999999999999,1.7142857142857142,1.4816045409242156,0.01),"Oracle irregular_full: mask 9");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,11,1,false,4,62,3,0.029999999999999999,4.4000000000000004,2.7999999999999998,2,1.1631508098056809,0.01),"Oracle irregular_full: mask 11");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,13,1,true,4,55,3,0.029999999999999999,4.4000000000000004,2.3999999999999999,1.7142857142857142,0.95551144502743635,0.01),"Oracle irregular_full: mask 13");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,15,1,true,8,79,4,0.040000000000000001,4.4000000000000004,2.7999999999999998,2,0.58778666490211906,0.01),"Oracle irregular_full: mask 15");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,17,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 17");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,19,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 19");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,21,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 21");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,23,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 23");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,25,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 25");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,27,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 27");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,29,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 29");
    Check(OracleMaskMatches(market,c,ladder,signal,config,95,frontier,31,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_full: mask 31");
   }
   {
    // irregular_sell_paid
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=100; c.tick.ask=101; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=50; c.cost=50; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_SELL; signal.pivot_index=2; signal.pivot=100;
    ladder.prices[0]=78; ladder.sell_zone[0]=VG_DEEP;
    ladder.prices[1]=91; ladder.sell_zone[1]=VG_DEEP;
    ladder.prices[2]=100; ladder.sell_zone[2]=VG_DEEP;
    ladder.prices[3]=106; ladder.sell_zone[3]=VG_DEEP;
    ladder.prices[4]=113; ladder.sell_zone[4]=VG_DEEP;
    ladder.prices[5]=122; ladder.sell_zone[5]=VG_DEEP;
    ladder.prices[6]=130; ladder.sell_zone[6]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,105,selected,frontier,report);
    Check(found==true && report.complete && report.expected==16 &&
          report.pruned==8 && report.evaluated==8 &&
          report.feasible==8 && report.unvisited==0 && ArraySize(frontier)==7 && VGPlanMask(selected.plan)==9,
          "Oracle irregular_sell_paid: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,1,1,true,1,7,1,0.01,0,0.40000000000000002,0.40000000000000002,EMPTY_VALUE,0.01),"Oracle irregular_sell_paid: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,3,1,true,2,22,2,0.02,1.2,1,0.83333333333333337,0.18232155679395459,0.01),"Oracle irregular_sell_paid: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,5,1,true,2,33,2,0.02,2.6000000000000001,1.8,1.125,0.95551144502743635,0.01),"Oracle irregular_sell_paid: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,7,1,true,4,50,3,0.029999999999999999,2.6000000000000001,1.8,1.125,0.33647223662121289,0.01),"Oracle irregular_sell_paid: mask 7");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,9,1,true,2,40,2,0.02,4.4000000000000004,2.6000000000000001,1.8571428571428572,1.4816045409242156,0.01),"Oracle irregular_sell_paid: mask 9");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,11,1,false,4,65,3,0.029999999999999999,4.4000000000000004,3,2.1428571428571428,1.1631508098056809,0.01),"Oracle irregular_sell_paid: mask 11");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,13,1,true,4,58,3,0.029999999999999999,4.4000000000000004,2.6000000000000001,1.8571428571428572,0.95551144502743635,0.01),"Oracle irregular_sell_paid: mask 13");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,15,1,true,8,83,4,0.040000000000000001,4.4000000000000004,3,2.1428571428571428,0.58778666490211906,0.01),"Oracle irregular_sell_paid: mask 15");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,17,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 17");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,19,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 19");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,21,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 21");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,23,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 23");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,25,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 25");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,27,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 27");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,29,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 29");
    Check(OracleMaskMatches(market,c,ladder,signal,config,105,frontier,31,0,false,0,0,0,0,0,0,0,0,0),"Oracle irregular_sell_paid: mask 31");
   }
   {
    // sparse_paid
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=50; c.cost=50; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100;
    ladder.prices[0]=70; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=78; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=87; ladder.buy_zone[2]=VG_EXCLUDED;
    ladder.prices[3]=94; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=100; ladder.buy_zone[4]=VG_DEEP;
    ladder.prices[5]=109; ladder.buy_zone[5]=VG_DEEP;
    ladder.prices[6]=122; ladder.buy_zone[6]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,85,selected,frontier,report);
    Check(found==true && report.complete && report.expected==8 &&
          report.pruned==4 && report.evaluated==4 &&
          report.feasible==4 && report.unvisited==0 && ArraySize(frontier)==4 && VGPlanMask(selected.plan)==9,
          "Oracle sparse_paid: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,1,1,true,1,7,1,0.01,0,0.40000000000000002,0.40000000000000002,EMPTY_VALUE,0.01),"Oracle sparse_paid: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,3,1,true,2,22,2,0.02,1.2,1,0.83333333333333337,0.18232155679395459,0.01),"Oracle sparse_paid: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,9,1,true,2,40,2,0.02,4.4000000000000004,2.6000000000000001,1.8571428571428572,1.4816045409242156,0.01),"Oracle sparse_paid: mask 9");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,11,1,true,4,65,3,0.029999999999999999,4.4000000000000004,3,2.1428571428571428,1.1631508098056809,0.01),"Oracle sparse_paid: mask 11");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,17,0,false,0,0,0,0,0,0,0,0,0),"Oracle sparse_paid: mask 17");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,19,0,false,0,0,0,0,0,0,0,0,0),"Oracle sparse_paid: mask 19");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,25,0,false,0,0,0,0,0,0,0,0,0),"Oracle sparse_paid: mask 25");
    Check(OracleMaskMatches(market,c,ladder,signal,config,85,frontier,27,0,false,0,0,0,0,0,0,0,0,0),"Oracle sparse_paid: mask 27");
   }
   {
    // margin_rejection
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=28;
    c.entry_cost=0; c.cost=0; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100;
    ladder.prices[0]=70; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=78; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=87; ladder.buy_zone[2]=VG_DEEP;
    ladder.prices[3]=94; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=100; ladder.buy_zone[4]=VG_DEEP;
    ladder.prices[5]=109; ladder.buy_zone[5]=VG_DEEP;
    ladder.prices[6]=122; ladder.buy_zone[6]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,150,selected,frontier,report);
    Check(found==true && report.complete && report.expected==16 &&
          report.pruned==8 && report.evaluated==8 &&
          report.feasible==2 && report.unvisited==0 && ArraySize(frontier)==2 && VGPlanMask(selected.plan)==3,
          "Oracle margin_rejection: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,1,1,true,1,6,1,0.01,0,0.20000000000000001,0.20000000000000001,EMPTY_VALUE,0.01),"Oracle margin_rejection: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,3,1,true,2,20,2,0.02,1.2,0.80000000000000004,0.66666666666666663,0.18232155679395459,0.01),"Oracle margin_rejection: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,5,2,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,7,2,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 7");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,9,2,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 9");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,11,2,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 11");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,13,2,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 13");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,15,2,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 15");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,17,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 17");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,19,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 19");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,21,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 21");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,23,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 23");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,25,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 25");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,27,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 27");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,29,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 29");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,31,0,false,0,0,0,0,0,0,0,0,0),"Oracle margin_rejection: mask 31");
   }
   {
    // volume_limit
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=0; c.cost=0; c.geometry_sigma=5;
    c.volume_limit=0.03; c.account_volume=0.01; c.recovery_offset=2;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100;
    ladder.prices[0]=70; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=78; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=87; ladder.buy_zone[2]=VG_DEEP;
    ladder.prices[3]=94; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=100; ladder.buy_zone[4]=VG_DEEP;
    ladder.prices[5]=109; ladder.buy_zone[5]=VG_DEEP;
    ladder.prices[6]=122; ladder.buy_zone[6]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,150,selected,frontier,report);
    Check(found==true && report.complete && report.expected==16 &&
          report.pruned==8 && report.evaluated==8 &&
          report.feasible==4 && report.unvisited==0 && ArraySize(frontier)==4 && VGPlanMask(selected.plan)==9,
          "Oracle volume_limit: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,1,1,true,1,6,1,0.01,0,0.20000000000000001,0.20000000000000001,EMPTY_VALUE,0.01),"Oracle volume_limit: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,3,1,true,2,20,2,0.02,1.2,0.80000000000000004,0.66666666666666663,0.18232155679395459,0.01),"Oracle volume_limit: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,5,1,true,2,31,2,0.02,2.6000000000000001,1.6000000000000001,1,0.95551144502743635,0.01),"Oracle volume_limit: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,7,2,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 7");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,9,1,true,2,38,2,0.02,4.4000000000000004,2.3999999999999999,1.7142857142857142,1.4816045409242156,0.01),"Oracle volume_limit: mask 9");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,11,2,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 11");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,13,2,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 13");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,15,2,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 15");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,17,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 17");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,19,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 19");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,21,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 21");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,23,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 23");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,25,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 25");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,27,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 27");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,29,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 29");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,31,0,false,0,0,0,0,0,0,0,0,0),"Oracle volume_limit: mask 31");
   }
   {
    // bootstrap
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.03; c.minimum=0.01; c.step=0.01; c.maximum=1.00;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=0; c.cost=0; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=2;
    c.cost_bootstrap=true;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=2; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100;
    ladder.prices[0]=70; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=78; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=87; ladder.buy_zone[2]=VG_DEEP;
    ladder.prices[3]=94; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=100; ladder.buy_zone[4]=VG_DEEP;
    ladder.prices[5]=109; ladder.buy_zone[5]=VG_DEEP;
    ladder.prices[6]=122; ladder.buy_zone[6]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,20,selected,frontier,report);
    Check(found==true && report.complete && report.expected==1 &&
          report.pruned==0 && report.evaluated==1 &&
          report.feasible==1 && report.unvisited==0 && ArraySize(frontier)==1 && VGPlanMask(selected.plan)==1,
          "Oracle bootstrap: complete search, frontier size and winner");
    c.base=c.minimum;
    Check(OracleMaskMatches(market,c,ladder,signal,config,20,frontier,1,1,true,1,6,1,0.01,0,0.20000000000000001,0.20000000000000001,EMPTY_VALUE,0.01),"Oracle bootstrap: mask 1");
   }
   {
    // recovery_size_cap
    VGPlanningContext c; ZeroMemory(c);
    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;
    c.base=0.01; c.minimum=0.01; c.step=0.01; c.maximum=0.02;
    c.tick.bid=99; c.tick.ask=100; c.tick_size=1; c.free_margin=1000;
    c.entry_cost=100; c.cost=100; c.geometry_sigma=5;
    c.volume_limit=0.00; c.account_volume=0.00; c.recovery_offset=1;
    c.cost_bootstrap=false;
    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count=7; ladder.classified=true; ladder.sigma=5;
    VGConfig config; ZeroMemory(config);
    config.max_grid_entries=5; config.recovery_offset=1; config.invalidation_offset=1;
    VGEntrySignal signal; ZeroMemory(signal); signal.direction=VG_BUY; signal.pivot_index=4; signal.pivot=100;
    ladder.prices[0]=70; ladder.buy_zone[0]=VG_DEEP;
    ladder.prices[1]=78; ladder.buy_zone[1]=VG_DEEP;
    ladder.prices[2]=87; ladder.buy_zone[2]=VG_DEEP;
    ladder.prices[3]=94; ladder.buy_zone[3]=VG_DEEP;
    ladder.prices[4]=100; ladder.buy_zone[4]=VG_DEEP;
    ladder.prices[5]=109; ladder.buy_zone[5]=VG_DEEP;
    ladder.prices[6]=122; ladder.buy_zone[6]=VG_DEEP;
    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;
    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,150,selected,frontier,report);
    Check(found==true && report.complete && report.expected==16 &&
          report.pruned==8 && report.evaluated==8 &&
          report.feasible==4 && report.unvisited==0 && ArraySize(frontier)==4 && VGPlanMask(selected.plan)==5,
          "Oracle recovery_size_cap: complete search, frontier size and winner");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,1,1,true,1,8,1,0.01,0,0.59999999999999998,0.59999999999999998,EMPTY_VALUE,0.01),"Oracle recovery_size_cap: mask 1");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,3,1,true,2,24,2,0.02,1.2,1.2,1,0.18232155679395459,0.01),"Oracle recovery_size_cap: mask 3");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,5,1,true,2,46,3,0.029999999999999999,2.6000000000000001,1.6000000000000001,1,0.95551144502743635,0.01),"Oracle recovery_size_cap: mask 5");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,7,1,true,4,64,4,0.040000000000000001,2.6000000000000001,1.6000000000000001,1,0.33647223662121289,0.01),"Oracle recovery_size_cap: mask 7");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,9,2,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 9");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,11,2,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 11");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,13,2,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 13");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,15,2,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 15");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,17,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 17");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,19,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 19");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,21,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 21");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,23,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 23");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,25,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 25");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,27,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 27");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,29,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 29");
    Check(OracleMaskMatches(market,c,ladder,signal,config,150,frontier,31,0,false,0,0,0,0,0,0,0,0,0),"Oracle recovery_size_cap: mask 31");
   }
  }
#endif
