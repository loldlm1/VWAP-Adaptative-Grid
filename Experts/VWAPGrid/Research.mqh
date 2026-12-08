#ifndef VWAP_GRID_RESEARCH_MQH
#define VWAP_GRID_RESEARCH_MQH
#include "Shadow.mqh"
#include "GeometryReplay.mqh"
#include "ContextualDecision.mqh"

string VGRNum(const double value)
  { return VGValidNumber(value) ? DoubleToString(value,10) : "NA"; }

// Keep historical depth-based fields intact and append an unambiguous
// selected-entry denominator. This is observational, never a trading input.
string VGRClosedPlanFields(const VGPlan &plan,const int reached,const int filled)
  {
   const int depth=plan.depth;
   const int entries=VGPlannedCount(plan);
   return StringFormat("planned=%d;reached=%d;filled=%d;fill_ratio=%s;planned_depth=%d;planned_entries=%d;selected_fill_ratio=%s",
                       depth,reached,filled,VGRNum(depth>0 ? (double)filled/depth : EMPTY_VALUE),
                       depth,entries,VGRNum(entries>0 && filled>=0 && filled<=entries ? (double)filled/entries : EMPTY_VALUE));
  }

// Encode separators in externally supplied detail values; CSV quoting is separate.
string VGRKV(const string value)
  {
   string escaped=value;
   StringReplace(escaped,"%","%25"); StringReplace(escaped,";","%3B");
   StringReplace(escaped,"=","%3D"); StringReplace(escaped,"\r","%0D"); StringReplace(escaped,"\n","%0A");
   return escaped;
  }

string VGRField(const string value)
  {
   string escaped=value;
   StringReplace(escaped,"\"","\"\"");
   StringReplace(escaped,"\r"," ");
   StringReplace(escaped,"\n"," ");
   return "\""+escaped+"\"";
  }

struct VGRExcursion
  {
   bool valid;
   long first,last,first_be,underwater,unknown;
   double minimum,maximum,previous;
   bool previous_valid;
  };

void VGRObserveNet(VGRExcursion &s,const long now,const bool valid,const double net)
  {
   if(s.last>0 && now>=s.last)
     {
      if(!s.previous_valid || !valid) s.unknown+=now-s.last;
      else if(s.previous<0.0) s.underwater+=now-s.last;
     }
   s.last=now;
   s.previous_valid=valid && VGValidNumber(net);
   if(!s.previous_valid) return;
   s.previous=net;
   if(!s.valid)
     { s.valid=true; s.first=now; s.minimum=net; s.maximum=net; }
   s.minimum=MathMin(s.minimum,net);
   s.maximum=MathMax(s.maximum,net);
   if(net>=0.0 && s.first_be==0) s.first_be=now;
  }

struct VGRPost
  {
   long id,start,last,first_boundary,best_time,worst_time;
   VG_DIRECTION direction;
   double reference,volume,boundary,best,worst,best_before_boundary;
  };

void VGRPostObserve(VGRPost &s,const long now,const double quote)
  {
   if(now<s.start || now>s.start+3600000 || !VGValidNumber(quote)) return;
   const double move=(double)s.direction*(quote-s.reference);
   s.last=now;
   if(move>s.best) { s.best=move; s.best_time=now; }
   if(move<s.worst) { s.worst=move; s.worst_time=now; }
   if(s.first_boundary==0 &&
      (s.direction==VG_BUY ? quote<=s.boundary : quote>=s.boundary))
      s.first_boundary=now;
   if(s.first_boundary==0) s.best_before_boundary=MathMax(s.best_before_boundary,move);
  }

class CVGResearch
  {
private:
   int m_file;
   string m_buffer,m_symbol,m_name;
   long m_seq,m_time;
   double m_bid,m_ask;
   VGRPost m_post[];
   VGShadowCohort m_shadows[];
   VGGeometryReplay m_geometry[];
   long m_shadow_attempt;
   long m_active;
   VGRExcursion m_exc;
   double m_last_volume;
   long m_last_sample;
   bool m_started;
   long m_protection_id,m_peak_sample;
   string m_block_key,m_sync_key,m_attempt_key;

   void Flush()
     {
      if(m_file==INVALID_HANDLE || StringLen(m_buffer)==0) return;
      const int expected=StringLen(m_buffer);
      const uint written=FileWriteString(m_file,m_buffer);
      m_buffer="";
      if(written<(uint)expected)
        {
         FileClose(m_file); m_file=INVALID_HANDLE;
         Print("VG RESEARCH: write failed; telemetry disabled, trading unchanged");
        }
     }

   string ShadowName(const int policy)
     { return policy==0 ? "STRUCTURAL" : "ADAPTIVE_"+IntegerToString((int)VGShadowPercent(policy)); }

   void ShadowResult(const VGShadowCohort &c,const int policy)
     {
      const VGShadowPolicy s=c.policies[policy];
      const bool exited=s.status==VG_SHADOW_EXIT;
      const double capture=(exited && s.observed && s.peak>0.0 ? s.net/s.peak : EMPTY_VALUE);
      Event(exited ? "SHADOW_RESULT" : "SHADOW_CENSORED",c.id,0,
         StringFormat("policy=%s;start_ms=%I64d;horizon_ms=%I64d;last_ms=%I64d;holding_ms=%I64d;reason=%s;quote=%s;net_est=%s;mark_est=%s;peak=%s;giveback=%s;capture=%s;shortfall=%s;max_shortfall=%s;rollover=%d;cost_known=%d;stop=%s",
         ShadowName(policy),c.start,c.horizon,s.last,s.observed ? s.last-c.start : 0,
         EnumToString(s.reason),VGRNum(s.quote),VGRNum(exited ? s.net : EMPTY_VALUE),
         VGRNum(!exited && s.observed ? s.net : EMPTY_VALUE),VGRNum(s.peak),
         VGRNum(exited && s.observed ? s.peak-s.net : EMPTY_VALUE),VGRNum(capture),
         VGRNum(s.shortfall),VGRNum(s.max_shortfall),(int)s.rollover,(int)c.costs_known,
         VGRNum(s.protection.active ? s.protection.stop : EMPTY_VALUE)));
     }

   bool ShadowAdvance(VGShadowCohort &c,const MqlTick &tick)
     {
      CVGExitProjection projection;
      projection.symbol=m_symbol; projection.direction=c.plan.direction;
      projection.ledger=c.ledger; projection.cost=c.cost; projection.count=c.count;
      for(int j=0;j<c.count;j++) projection.legs[j]=c.legs[j];
      VGExitMarket m;
      m.quote=(c.plan.direction==VG_BUY ? tick.bid : tick.ask);
      m.tick_size=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE);
      const double point=SymbolInfoDouble(m_symbol,SYMBOL_POINT);
      m.stops=point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_STOPS_LEVEL);
      m.freeze=point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_FREEZE_LEVEL);
      m.time_ms=tick.time_msc;
      bool done=true;
      for(int k=0;k<VG_SHADOW_POLICIES;k++)
        {
         if(c.policies[k].status==VG_SHADOW_OPEN)
           {
            VGShadowStep(projection,c.plan,c.deepest,c.executed,c.fixed_max,c.trailing_offset,
                         c.loss_cap,c.costs_known,k,c.start,c.horizon,m,c.policies[k],c.planning_policy);
            if(c.policies[k].status!=VG_SHADOW_OPEN) ShadowResult(c,k);
           }
         if(c.policies[k].status==VG_SHADOW_OPEN) done=false;
        }
      return done;
     }

   void GeometryResult(const VGGeometryReplay &r)
     {
      const bool exited=r.status==VG_GEOMETRY_EXIT;
      Event(exited ? "GEOMETRY_REPLAY_RESULT" : "GEOMETRY_REPLAY_CENSORED",0,0,
         StringFormat("opportunity=%I64d;mask=%d;reason=%s;start_ms=%I64d;last_ms=%I64d;horizon_ms=%I64d;recovery_ms=%I64d;filled_mask=%d;missed_mask=%d;retired_mask=%d;quote=%s;net_est=%s;budget_r=%s;mark_est=%s;peak=%s;trough=%s;label_eligible=0",
            r.opportunity,VGPlanMask(r.plan),r.reason,r.start,r.last,r.horizon,r.recovery_ms,r.filled_mask,r.missed_mask,r.retired_mask,
            VGRNum(r.exit_quote),VGRNum(exited ? r.mark : EMPTY_VALUE),VGRNum(exited ? VGRiskMultiple(r.mark,r.budget) : EMPTY_VALUE),
            VGRNum(r.mark),VGRNum(r.peak),VGRNum(r.trough)));
     }
   void GeometryFill(const VGGeometryReplay &r)
     {
      const int i=r.context.live_count-1;
      Event("GEOMETRY_REPLAY_FILL",0,r.deepest,
         StringFormat("opportunity=%I64d;mask=%d;fill_ms=%I64d;price=%s;volume=%s;ledger=%s;filled_mask=%d;assumption=OBSERVED_QUOTE",
            r.opportunity,VGPlanMask(r.plan),r.last,VGRNum(r.context.live[i].price),VGRNum(r.context.live[i].volume),
            VGRNum(r.context.ledger),r.filled_mask));
     }

   void PostResult(const VGRPost &p,const bool complete)
     {
      double money_best=EMPTY_VALUE,money_worst=EMPTY_VALUE;
      if(p.volume>0.0)
        {
         double v;
         if(OrderCalcProfit(VGOrderType(p.direction),m_symbol,p.volume,p.reference,
                            p.reference+(double)p.direction*p.best,v)) money_best=v;
         if(OrderCalcProfit(VGOrderType(p.direction),m_symbol,p.volume,p.reference,
                            p.reference+(double)p.direction*p.worst,v)) money_worst=v;
        }
      Event("POST_EXIT",p.id,0,
            StringFormat("complete=%d;start_ms=%I64d;last_ms=%I64d;direction=%d;reference=%s;volume=%s;boundary=%s;best_move=%s;worst_move=%s;best_before_boundary=%s;boundary_ms=%I64d;best_ms=%I64d;worst_ms=%I64d;gross_best_est=%s;gross_worst_est=%s",
                         (int)complete,p.start,p.last,(int)p.direction,VGRNum(p.reference),
                         VGRNum(p.volume),VGRNum(p.boundary),VGRNum(p.best),VGRNum(p.worst),
                         VGRNum(p.best_before_boundary),p.first_boundary,p.best_time,p.worst_time,
                         VGRNum(money_best),VGRNum(money_worst)));
     }

public:
   CVGResearch(void) { m_file=INVALID_HANDLE; m_started=false; }
   bool Enabled() { return m_file!=INVALID_HANDLE; }

   void Init(const bool enabled,const string symbol,const VGConfig &c)
     {
      if(!enabled) return;
      if(MQLInfoInteger(MQL_OPTIMIZATION)) { Print("VG RESEARCH: detailed CSV suppressed in optimization"); return; }
      m_symbol=symbol;
      string safe=symbol;
      StringReplace(safe,"/","_"); StringReplace(safe,"\\","_");
      StringReplace(safe,":","_"); StringReplace(safe,"*","_"); StringReplace(safe,"?","_");
      const string stamp=StringFormat("%I64d_%I64u",(long)TimeLocal(),GetTickCount64());
      m_name="VWAPGrid_Research_"+safe+"_"+stamp+".csv";
      if(FileIsExist(m_name,FILE_COMMON))
         m_name="VWAPGrid_Research_"+safe+"_"+stamp+"_"+IntegerToString((long)GetMicrosecondCount())+".csv";
      if(FileIsExist(m_name,FILE_COMMON)) { Print("VG RESEARCH: name collision; export disabled"); return; }
      m_file=FileOpen(m_name,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON,0,CP_UTF8);
      if(m_file==INVALID_HANDLE) { Print("VG RESEARCH: cannot open export; trading unchanged"); return; }
      m_seq=0; m_time=0; m_bid=EMPTY_VALUE; m_ask=EMPTY_VALUE;
      m_active=0; m_last_volume=0.0; m_last_sample=0; m_started=false;
      m_protection_id=0; m_peak_sample=0; m_block_key=""; m_sync_key=""; m_attempt_key="";
      ZeroMemory(m_exc);
      ArrayResize(m_post,0);
      ArrayResize(m_shadows,0); m_shadow_attempt=0;
      ArrayResize(m_geometry,0);
      m_buffer="seq,time_msc,basket,event,level,bid,ask,detail\r\n";
      Event("RUN",0,0,StringFormat("schema=5;version=0.6.0;symbol=%s;currency=%s;tester=%d;macro=%s;pivot=%s;micro=%s;pivot_type=%s;entry_mode=%s;deviation=%s;initial_lot=%s;max_levels=%d;fixed_tp=%d;recovery_offset=%d;trailing_offset=%d;invalidation_offset=%d;regime=%d;loss_cap=%s;tick_size=%s;volume_min=%s;volume_step=%s;volume_max=%s;stops_points=%d;freeze_points=%d;deposit=%s;leverage=%d;exit_policy=%s;profit_lock_percent=%s;planning_policy=%s;grid_risk_percent=%s;grid_risk_active=%d;geometry_rule=%s;prefer_multi_entry=%s",
                  VGRKV(symbol),VGRKV(AccountInfoString(ACCOUNT_CURRENCY)),(int)MQLInfoInteger(MQL_TESTER),
                  EnumToString(c.macro_tf),EnumToString(c.pivot_tf),EnumToString(c.micro_tf),
                  EnumToString(c.pivot_type),EnumToString(c.entry_mode),VGRNum(c.deviation),
                  VGRNum(c.initial_lot),c.max_levels,c.fixed_tp_max,c.recovery_offset,c.trailing_offset,
                  c.invalidation_offset,(int)c.regime_filter,VGRNum(c.loss_cap),
                  VGRNum(SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE)),
                  VGRNum(SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN)),
                  VGRNum(SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP)),
                  VGRNum(SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX)),
                  (int)SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL),
                  (int)SymbolInfoInteger(symbol,SYMBOL_TRADE_FREEZE_LEVEL),
                  VGRNum(AccountInfoDouble(ACCOUNT_BALANCE)),(int)AccountInfoInteger(ACCOUNT_LEVERAGE),EnumToString(c.exit_policy),
                  VGRNum(c.exit_policy==ADAPTIVE ? c.profit_lock_percent : 50.0),EnumToString(c.planning_policy),
                  VGRNum(VGNormalizedPolicy(c.planning_policy) ? c.grid_risk_percent : EMPTY_VALUE),
                  (int)VGNormalizedPolicy(c.planning_policy),
                  (c.planning_policy==RECOVERY_EFFICIENT ? EnumToString(c.geometry_rule) : "NA"),
                  (c.planning_policy==RECOVERY_EFFICIENT ? IntegerToString((int)c.prefer_multi_entry) : "NA")));
      Event("RUN_CONFIG",0,0,"run_id="+stamp+";source_sha=NA;terminal_build="+IntegerToString((int)TerminalInfoInteger(TERMINAL_BUILD))+
            ";profile="+EnumToString(c.profile)+";custom="+IntegerToString((int)c.custom_profile)+
            ";entry_cap="+IntegerToString(c.max_grid_entries)+";strategy_risk_percent="+VGRNum(c.account_risk_percent)+
            ";tester_model=NA;tester_dates=NA;tick_history_id=NA;broker_cost_provenance=see_COST_MODEL_and_native_report;opportunity_context=1;economic_universe=1;contextual_decision=1;geometry_replay="+IntegerToString((int)MQLInfoInteger(MQL_TESTER)));
      Print("VG RESEARCH: Common\\Files\\",m_name);
     }

   void Event(const string kind,const long id,const int level,const string detail)
     {
      if(!Enabled()) return;
      m_seq++;
      m_buffer+=StringFormat("%I64d,%I64d,%I64d,%s,%d,%s,%s,%s\r\n",
                            m_seq,m_time,id,VGRField(kind),level,VGRNum(m_bid),
                            VGRNum(m_ask),VGRField(detail));
      if(StringLen(m_buffer)>=32768) Flush();
     }

   void ShadowUnavailable(const long id,const string reason)
     {
      if(!Enabled() || id<=0 || m_shadow_attempt==id) return;
      m_shadow_attempt=id;
      for(int k=0;k<VG_SHADOW_POLICIES;k++)
         Event("SHADOW_CENSORED",id,0,"policy="+ShadowName(k)+";reason="+reason+
               ";start_ms="+IntegerToString(m_time)+";net_est=NA;mark_est=NA");
     }

   void ShadowStart(const long id,const VGPlan &plan,const int deepest,const int executed,
                    const int fixed_max,const int trailing_offset,const ENUM_TIMEFRAMES pivot_tf,
                    const long reached,const double loss_cap,const bool costs_known,
                    CVGExitProjection &projection,const MqlTick &tick,
                    const VG_PLANNING_POLICY planning_policy=LEGACY_PLAN)
     {
      if(!Enabled() || id<=0 || m_shadow_attempt==id) return;
      const long horizon=VGShadowHorizon(pivot_tf);
      if(horizon<=0 || projection.count<1 || projection.count>VG_MAX_MEMBERS)
        { ShadowUnavailable(id,"unsupported_snapshot"); return; }
      const int n=ArraySize(m_shadows);
      if(n>=VG_SHADOW_LIMIT || ArrayResize(m_shadows,n+1,16)!=n+1)
        { ShadowUnavailable(id,"capacity"); return; }
      m_shadow_attempt=id;
      VGShadowCohort c;
      ZeroMemory(c);
      c.id=id; c.start=tick.time_msc; c.horizon=horizon; c.plan=plan;
      c.planning_policy=planning_policy;
      c.deepest=deepest; c.executed=executed; c.fixed_max=fixed_max;
      c.trailing_offset=trailing_offset; c.loss_cap=loss_cap;
      c.count=projection.count; c.ledger=projection.ledger; c.cost=projection.cost; c.costs_known=costs_known;
      string legs="",ladder="";
      for(int i=0;i<c.count;i++)
        {
         c.legs[i]=projection.legs[i];
         // No raw position/order identifiers in hypothetical state or export.
         c.legs[i].ticket=0; c.legs[i].identifier=0;
         legs+=(i==0 ? "" : "|")+VGRNum(c.legs[i].price)+":"+VGRNum(c.legs[i].volume)+":"+VGRNum(c.legs[i].swap);
        }
      for(int i=0;i<plan.ladder.count;i++) ladder+=(i==0 ? "" : "|")+VGRNum(plan.ladder.prices[i]);
      for(int k=0;k<VG_SHADOW_POLICIES;k++) VGShadowInit(c.policies[k],reached);
      const double point=SymbolInfoDouble(m_symbol,SYMBOL_POINT);
      Event("SHADOW_START",id,0,StringFormat("start_ms=%I64d;horizon_ms=%I64d;direction=%d;deepest=%d;executed=%d;fixed_max=%d;trailing_offset=%d;reached=%I64d;invalidation=%s;loss_cap=%s;ledger=%s;cost_per_lot=%s;cost_known=%d;legs=%s;ladder=%s;tick_size=%s;stops=%s;freeze=%s;policies=STRUCTURAL|ADAPTIVE_25|ADAPTIVE_50|ADAPTIVE_75",
         c.start,c.horizon,(int)plan.direction,deepest,executed,fixed_max,trailing_offset,reached,
         VGRNum(VGInvalidation(plan)),VGRNum(loss_cap),VGRNum(c.ledger),VGRNum(c.cost),(int)costs_known,legs,ladder,
         VGRNum(SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE)),
         VGRNum(point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_STOPS_LEVEL)),
         VGRNum(point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_FREEZE_LEVEL))));
      if(ShadowAdvance(c,tick)) ArrayResize(m_shadows,n);
      else m_shadows[n]=c;
     }

   void Protection(const long id,const VGExitDecision &d,const VGExitState &prior,
                   const VGProtectionView &p,const bool costs_known,const double volume,
                   const bool rejected)
     {
      if(!Enabled() || id<=0) return;
      if(m_protection_id!=id)
        {
         m_protection_id=id; m_peak_sample=0; m_block_key=""; m_sync_key=""; m_attempt_key="";
        }
      string server_stops="";
      for(int i=0;i<p.members && i<VG_MAX_MEMBERS;i++)
         server_stops+=(i==0 ? "" : "|")+VGRNum(p.server_stops[i]);
      VGExitState committed=d.next;
      if(rejected) committed=prior;
      const string detail=StringFormat("active=%d;route=%s;activation_ms=%I64d;target=%s;current_net=%s;cost_known=%d;volume=%s;peak=%s;desired=%s;money_stop=%s;structural_stop=%s;committed_stop=%s;group_net_est=%s;broker_net_est=%s;shortfall=%s;confirmed=%d;members=%d",
         (int)committed.active,EnumToString(committed.route),committed.activation_ms,VGRNum(d.target),
         VGRNum(d.current_net),(int)costs_known,VGRNum(volume),VGRNum(p.peak),
         VGRNum(p.desired),VGRNum(d.monetary),VGRNum(d.structural),
         VGRNum(committed.active ? committed.stop : EMPTY_VALUE),VGRNum(p.group_net),
         VGRNum(p.broker_net),VGRNum(p.shortfall),p.confirmed,p.members)+";server_stops="+server_stops;
      const string reason=(rejected ? "broker_validation" :
         (!costs_known ? "unknown_cost" : (!VGValidNumber(d.current_net) ? "projection" : "no_feasible_improvement")));
      const string attempt_key=VGRNum(d.target)+";"+reason;
      if(d.attempt && !prior.active && (d.activated || d.fallback || m_attempt_key!=attempt_key))
        { Event("ACTIVATION_ATTEMPT",id,0,detail); m_attempt_key=attempt_key; }
      if(d.activated && !rejected) Event("PROFIT_ACTIVATED",id,0,detail);
      if(d.fallback) Event("ACTIVATION_FALLBACK",id,0,detail+";reason="+reason);
      if(d.next.active && !rejected && (d.activated || (d.next.peak>prior.peak && m_time-m_peak_sample>=1000)))
        { Event("PROFIT_PEAK",id,0,detail); m_peak_sample=m_time; }
      if(d.advanced && !rejected) Event("PROFIT_LOCK_UPDATE",id,0,detail);
      const bool blocked=(rejected || ((d.attempt || prior.active) && !d.advanced &&
                          (!VGValidNumber(p.group_net) || (VGValidNumber(p.shortfall) && p.shortfall>0.0))));
      if(blocked && m_block_key!=reason)
        { Event("PROFIT_LOCK_BLOCKED",id,0,detail+";reason="+reason); m_block_key=reason; }
      if(!blocked) m_block_key="";
      const string sync_key=IntegerToString(p.confirmed)+"/"+IntegerToString(p.members)+";"+VGRNum(committed.active ? committed.stop : EMPTY_VALUE)+";"+server_stops;
      if(d.next.active && !rejected && sync_key!=m_sync_key)
        { Event("BROKER_SL_SYNC",id,0,detail); m_sync_key=sync_key; }
     }

   void ContextualDecision(const long opportunity,const VGResearchUniverse &universe,const long decision_ms)
     {
      if(!Enabled()) return;
      // Deliberately no approved model loader or activation path in v0.6.0.
      VGContextualEvidence evidence; ZeroMemory(evidence);
      VGContextualScore scores[];
      const VGContextualDecision d=VGContextualEvaluate(universe,evidence,scores,decision_ms);
      Event("CONTEXTUAL_DECISION",0,0,StringFormat("opportunity=%I64d;status=%s;reason=%s;mask=NA;model=NA;utility=NA",
            opportunity,d.status,d.reason));
     }

   // Only the native Tester receives hypothetical entry/geometry paths.
   void GeometryStart(const long opportunity,const VGPlanningContext &context,const VGResearchUniverse &universe,
                      const double budget,const double ceiling,const VGConfig &config,const VG_COST_QUALITY quality)
     {
      if(!Enabled() || !MQLInfoInteger(MQL_TESTER) || !universe.complete) return;
      const long horizon=VGShadowHorizon(config.pivot_tf);
      for(int i=0;i<universe.count && Enabled();i++)
        {
         VGGeometryReplay r;
         const bool started=VGGeometryBegin(r,opportunity,context,universe.items[i],budget,ceiling,
                                           config.profit_lock_percent,horizon,quality);
         Event("GEOMETRY_REPLAY_START",0,0,
            StringFormat("opportunity=%I64d;mask=%d;incumbent=%d;start_ms=%I64d;horizon_ms=%I64d;budget=%s;limit=%s;entry_cost=%s;exit_cost=%s;quality=%s;assumption=OBSERVED_QUOTE;label_eligible=0",
               opportunity,VGPlanMask(r.plan),(int)(i==0),r.start,horizon,VGRNum(budget),VGRNum(r.limit),
               VGRNum(context.costs_known ? context.entry_cost : EMPTY_VALUE),VGRNum(context.costs_known ? context.cost : EMPTY_VALUE),EnumToString(quality)));
         if(!started) { GeometryResult(r); continue; }
         const int n=ArraySize(m_geometry);
         if(n>=VG_GEOMETRY_REPLAY_LIMIT || ArrayResize(m_geometry,n+1,8)!=n+1)
           { VGGeometryCensor(r,"CAPACITY"); r.filled_mask=0; GeometryResult(r); continue; }
         m_geometry[n]=r; GeometryFill(r);
        }
     }
   void GeometryInvalidate(const string reason)
     {
      if(Enabled()) for(int i=0;i<ArraySize(m_geometry);i++)
        { VGGeometryCensor(m_geometry[i],reason); GeometryResult(m_geometry[i]); }
      ArrayResize(m_geometry,0);
     }
   void GeometryTick(const MqlTick &tick,const VGVWAPSnapshot &macro,const bool market_ready,
                     const bool buy_allowed,const bool sell_allowed,const VG_COST_QUALITY quality,
                     const double entry_cost,const double exit_cost)
     {
      if(!Enabled() || ArraySize(m_geometry)==0) return;
      CVGPlanningMarket market; market.symbol=m_symbol;
      CVGExitProjection projection; projection.symbol=m_symbol;
      VGExitMarket constraints; ZeroMemory(constraints);
      const double point=SymbolInfoDouble(m_symbol,SYMBOL_POINT);
      constraints.tick_size=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE);
      constraints.stops=point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_STOPS_LEVEL);
      constraints.freeze=point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_FREEZE_LEVEL);
      for(int i=ArraySize(m_geometry)-1;i>=0 && Enabled();i--)
        {
         VGGeometryReplay r=m_geometry[i];
         const int prior_count=r.context.live_count,prior_missed=r.missed_mask,prior_retired=r.retired_mask;
         const double prior_stop=r.protection.stop; const bool prior_active=r.protection.active;
         const bool allowed=market_ready && VGAdaptiveAdditionPermission(VGMacroRelation(r.plan.direction,tick.bid,tick.ask,macro),
                             r.plan.direction==VG_BUY ? buy_allowed : sell_allowed);
         if(quality!=VG_COST_KNOWN || entry_cost!=r.context.entry_cost || exit_cost!=r.context.cost)
            VGGeometryCensor(r,"COST_CHANGED");
         else VGGeometryStep(market,projection,r,tick,constraints,allowed);
         if(r.context.live_count>prior_count) GeometryFill(r);
         if(prior_missed!=r.missed_mask || prior_retired!=r.retired_mask)
            Event("GEOMETRY_REPLAY_LEVELS",0,0,StringFormat("opportunity=%I64d;mask=%d;missed_mask=%d;retired_mask=%d",
                  r.opportunity,VGPlanMask(r.plan),r.missed_mask,r.retired_mask));
         if(r.protection.active && (!prior_active || prior_stop!=r.protection.stop))
            Event("GEOMETRY_REPLAY_PROTECTION",0,0,StringFormat("opportunity=%I64d;mask=%d;stop=%s;activation_ms=%I64d;peak=%s",
                  r.opportunity,VGPlanMask(r.plan),VGRNum(r.protection.stop),r.protection.activation_ms,VGRNum(r.protection.peak)));
         if(r.status==VG_GEOMETRY_OPEN) m_geometry[i]=r;
         else
           {
            GeometryResult(r); const int last=ArraySize(m_geometry)-1;
            if(i!=last) m_geometry[i]=m_geometry[last];
            ArrayResize(m_geometry,last);
           }
        }
     }

   void Tick(const MqlTick &tick)
     {
      if(!Enabled()) return;
      m_time=tick.time_msc; m_bid=tick.bid; m_ask=tick.ask;
      for(int i=ArraySize(m_shadows)-1;i>=0;i--)
        {
         if(ShadowAdvance(m_shadows[i],tick))
           {
            const int last=ArraySize(m_shadows)-1;
            if(i!=last) m_shadows[i]=m_shadows[last];
            ArrayResize(m_shadows,last);
           }
        }
      for(int i=ArraySize(m_post)-1;i>=0;i--)
        {
         VGRPost p=m_post[i];
         if(m_time>=p.start+3600000)
           {
            if(m_time==p.start+3600000)
               VGRPostObserve(p,m_time,p.direction==VG_BUY ? tick.bid : tick.ask);
            PostResult(p,true);
            const int last=ArraySize(m_post)-1;
            m_post[i]=m_post[last]; ArrayResize(m_post,last);
           }
         else
           {
            VGRPostObserve(p,m_time,p.direction==VG_BUY ? tick.bid : tick.ask);
            m_post[i]=p;
           }
        }
     }

   void Net(const long id,const bool valid,const double net,const double volume)
     {
      if(!Enabled() || id<=0 || volume<=0.0) return;
      if(m_active!=id)
        {
         if(m_started) Event("BASKET_CENSORED",m_active,0,"reason=identity_changed");
         m_active=id; ZeroMemory(m_exc); m_started=true; m_last_sample=0;
        }
      m_last_volume=volume;
      const bool new_extreme=valid && (!m_exc.valid || net<m_exc.minimum || net>m_exc.maximum);
      VGRObserveNet(m_exc,m_time,valid,net);
      if(m_last_sample==0 || m_time/60000!=m_last_sample/60000 || (new_extreme && m_time-m_last_sample>=1000))
        {
         Event("NET",id,0,"net="+VGRNum(valid ? net : EMPTY_VALUE)+";volume="+VGRNum(volume));
         m_last_sample=m_time;
        }
     }

   void Closed(const long id,const VG_DIRECTION direction,const double boundary,const double net,
               const VGPlan &plan,const int reached,const int filled,const string reason)
     {
      if(!Enabled()) return;
      const bool observed=m_started && m_active==id && m_exc.valid;
      if(observed) VGRObserveNet(m_exc,m_time,true,net);
      const double mfe=(observed ? MathMax(0.0,m_exc.maximum) : EMPTY_VALUE);
      const double mae=(observed ? MathMax(0.0,-m_exc.minimum) : EMPTY_VALUE);
      Event("BASKET_CLOSED",id,0,StringFormat("reason=%s;net=%s;%s;mfe=%s;mae=%s;capture=%s;first_sample_ms=%I64d;first_be_ms=%I64d;time_to_be_ms=%I64d;underwater_ms=%I64d;unknown_ms=%I64d",
            reason,VGRNum(net),VGRClosedPlanFields(plan,reached,filled),
            VGRNum(mfe),VGRNum(mae),VGRNum(observed && mfe>0.0 && net>0.0 ? net/mfe : EMPTY_VALUE),
            observed ? m_exc.first : 0,observed ? m_exc.first_be : 0,
            observed && m_exc.first_be>0 ? m_exc.first_be-m_exc.first : -1,
            observed ? m_exc.underwater : -1,observed ? m_exc.unknown : -1));
      VGRPost p;
      ZeroMemory(p);
      p.id=id; p.start=m_time; p.last=m_time; p.direction=direction;
      p.reference=(direction==VG_BUY ? m_bid : m_ask);
      p.boundary=boundary; p.volume=(m_active==id ? m_last_volume : 0.0);
      p.best_time=m_time; p.worst_time=m_time;
      VGRPostObserve(p,m_time,p.reference);
      int n=ArraySize(m_post);
      if(n>=256)
        { PostResult(m_post[0],false); m_post[0]=m_post[n-1]; n--; ArrayResize(m_post,n); }
      if(ArrayResize(m_post,n+1,32)==n+1) m_post[n]=p;
      else Event("POST_CENSORED",id,0,"reason=capacity");
      m_active=0; m_started=false; m_last_volume=0.0;
     }

   void Shutdown()
     {
      if(!Enabled()) return;
      if(m_started) Event("BASKET_CENSORED",m_active,0,
         "reason=run_end;mfe="+VGRNum(m_exc.valid ? MathMax(0.0,m_exc.maximum) : EMPTY_VALUE)+
         ";mae="+VGRNum(m_exc.valid ? MathMax(0.0,-m_exc.minimum) : EMPTY_VALUE));
      for(int i=0;i<ArraySize(m_shadows);i++)
         for(int k=0;k<VG_SHADOW_POLICIES;k++)
            if(m_shadows[i].policies[k].status==VG_SHADOW_OPEN)
              {
               m_shadows[i].policies[k].status=VG_SHADOW_CENSORED;
               m_shadows[i].policies[k].reason=VG_SHADOW_END;
               ShadowResult(m_shadows[i],k);
              }
      ArrayResize(m_shadows,0);
      GeometryInvalidate("RUN_END");
      for(int i=0;i<ArraySize(m_post);i++) PostResult(m_post[i],false);
      Event("RUN_END",0,0,"complete=1;rows="+IntegerToString(m_seq+1));
      Flush();
      if(Enabled()) { FileFlush(m_file); FileClose(m_file); m_file=INVALID_HANDLE; }
      Print("VG RESEARCH: export finished ",m_name);
     }
  };

CVGResearch vg_research;

#endif
