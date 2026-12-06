#ifndef VWAP_GRID_BASKET_ENGINE_MQH
#define VWAP_GRID_BASKET_ENGINE_MQH
#include "Research.mqh"
#include "ExitPolicy.mqh"
#include "Execution.mqh"
#include "Planning.mqh"
#include "MarketRegime.mqh"
#include "ExtendedPlanning.mqh"
#include "DurableMemory.mqh"
#include "StructuralClosure.mqh"
#include "OperationalState.mqh"

struct VGProfileView
  {
   string name;
   ENUM_TIMEFRAMES macro_tf,pivot_tf,micro_tf;
  };

struct VGBasketView
  {
   bool active,net_known,cost_known,trailing_armed,profit_active;
   bool reservation_known,recovery_only;
   VG_COST_QUALITY cost_quality;
   VGExtendedLadder current_extended;
   double reserved_risk,strategy_ceiling;
   VGExtendedLadder extended;
   VGProfileView current_profile,frozen_profile;
   string add_control;
   bool memory_ready;
   int memory_buy,memory_sell;
   double memory_buy_i,memory_buy_r,memory_sell_i,memory_sell_r;
   string memory_status,memory_buy_cause,memory_sell_cause;
   VG_EXIT_POLICY exit_policy;
   double profit_lock_percent;
   VG_PLANNING_POLICY planning_policy,requested_policy;
   VG_GEOMETRY_RULE geometry_rule;
   VG_GEOMETRY_FALLBACK geometry_fallback;
   bool prefer_multi_entry,volatility_ready;
   double planning_sigma,geometry_rbr,geometry_nrd,geometry_nsc,geometry_ase,initial_risk;
   double initiation_equity,risk_percent,risk_budget,actual_risk,remaining_risk;
   long actual_risk_ms,remaining_risk_ms;
   int structural_max;
   bool risk_overrun,remaining_stale;
   VGProtectionView protection;
   VG_BASKET_PHASE phase;
   VGPlan plan;
   int depth,executed,deepest,filled_mask,missed_mask;
   double volume,realized,floating,net,planned_loss,planned_margin;
   double be,tp,trail,invalidation,be_net,tp_net,trail_net,invalidation_net;
   bool be_valid,tp_valid,trail_valid,invalidation_valid;
   string status;
   bool status_urgent;
  };

void VGProjectBasketProfiles(const VGConfig &config,const VGBasketRecord &record,VGBasketView &out)
  {
   out.current_profile.name=EnumToString(config.profile)+(config.custom_profile ? " CUSTOM" : "");
   out.current_profile.macro_tf=config.macro_tf;
   out.current_profile.pivot_tf=config.pivot_tf;
   out.current_profile.micro_tf=config.micro_tf;
   if(!out.active) return;
   out.frozen_profile.name=record.profile<0 ? "LEGACY CUSTOM" :
      EnumToString((VG_TIMEFRAME_PROFILE)record.profile)+(record.custom_profile ? " CUSTOM" : "");
   out.frozen_profile.macro_tf=record.macro_tf;
   out.frozen_profile.pivot_tf=record.pivot_tf;
   out.frozen_profile.micro_tf=record.micro_tf;
  }

class CVGBasketEngine
  {
private:
   VGConfig m_config;
   string m_symbol,m_path,m_status;
   string m_operational_state,m_operational_reason;
   long m_operational_identity;
   int m_lock;
   bool m_tester,m_dirty,m_cost_known,m_net_known,m_io_ok;
   double m_cost,m_entry_cost,m_deal_net,m_base,m_min,m_max,m_step;
   bool m_cost_history_dirty,m_tariff_applied;
   int m_cost_entry_samples,m_cost_exit_samples;
   VG_COST_QUALITY m_cost_quality;
   VGCostEvidence m_cost_evidence;
   bool m_have_cost_evidence;
   datetime m_last_cost_model;
   string m_cost_model_source;
   VGBasketRecord m_record;
   VGStructuralMemory m_memory;
   VGCloseEvidence m_close_proof;
   long m_memory_generation,m_last_memory_ms;
   datetime m_closure_retry;
   string m_memory_status,m_attribution_status;
   ulong m_memory_scope;
   bool m_memory_mask_valid;
   int m_memory_mask_count,m_memory_buy_mask,m_memory_sell_mask;
   double m_memory_prices[VG_EXTENDED_SLOTS];
   VGExposure m_live[VG_MAX_MEMBERS];
   int m_live_count;
   datetime m_retry,m_sl_retry,m_history_retry,m_cost_retry;
   bool m_reconciled,m_config_matches,m_unprotected,m_was_frozen;
   int m_closed_count,m_winners;
   double m_closed_net,m_worst_result,m_max_drawdown,m_max_exposure;
   datetime m_metric_save;
   long m_sequence;
   bool m_add_baseline,m_observed_add;
   double m_previous_add,m_observed_quote;
   int m_crossed_add_mask;
   string m_research_exit;
   bool m_research_previous;
   double m_research_quote;
   long m_research_id;
   long m_shadow_seen;
   double m_actual_risk,m_remaining_risk;
   long m_risk_ms,m_remaining_ms;
   long m_opportunity;
   string m_risk_state,m_target_state;
   long m_target_identity;
   int m_target_deepest,m_target_count;
   VG_COST_QUALITY m_target_quality;
   double m_target_ledger,m_target_cost,m_target_price;
   VG_TARGET_STATUS m_target_status;
   VGExposure m_target_legs[VG_MAX_MEMBERS];
   bool m_remaining_stale,m_risk_overrun;

   ulong Hash(const string value)
     {
      ulong hash=1469598103934665603;
      for(int i=0;i<StringLen(value);i++)
        { hash^=(ulong)StringGetCharacter(value,i); hash*=1099511628211; }
      return hash;
     }

   void Status(const string status)
     {
      if(status!=m_status)
        {
         m_status=status;
         if(vg_research.Enabled())
            vg_research.Event("STATUS",m_record.identity,0,
               StringFind(status,"ENTRY REJECTED:")==0 ? "ENTRY_REJECTED" : status);
         if(!MQLInfoInteger(MQL_OPTIMIZATION)) Print("VWAP Grid: ",status);
        }
     }

   string CurrentOperationalState(const datetime now,string &reason)
     {
      VGOperationalFacts f; ZeroMemory(f);
      f.phase=m_record.phase; f.storage_ok=m_io_ok;
      f.memory_ok=m_memory_status=="READY" && StructuralMemoryReady();
      f.ledger_ready=m_reconciled && m_net_known && !m_dirty;
      f.pending_entry=m_record.pending_level>0;
      f.pending_overdue=f.pending_entry && m_record.pending_time>0 && now>m_record.pending_time+5;
      f.unprotected=m_unprotected;
      f.risk_known=!VGNormalizedPolicy(m_record.planning_policy) || VGValidNumber(m_actual_risk);
      f.risk_overrun=m_risk_overrun; f.trailing=m_record.trailing_armed;
      f.recovery_only=m_record.recovery_only; f.config_matches=m_config_matches;
      f.add_ready=m_add_baseline;
      return VGOperationalState(f,reason);
     }

   void ResetRecord()
     {
      VGInitFlatRecord(m_record);
      ZeroMemory(m_close_proof); m_attribution_status="";
      m_live_count=0;
      m_deal_net=0.0;
      m_net_known=true;
      m_add_baseline=false; m_observed_add=false; m_crossed_add_mask=0;
      m_closure_retry=0;
      m_was_frozen=false;
      m_research_exit=""; m_research_previous=false; m_research_id=0; m_shadow_seen=0;
      m_actual_risk=EMPTY_VALUE; m_remaining_risk=EMPTY_VALUE;
      m_risk_ms=0; m_remaining_ms=0; m_remaining_stale=true; m_risk_overrun=false;
      m_risk_state=""; m_target_state=""; m_target_identity=0;
      m_target_status=VG_TARGET_UNAVAILABLE; m_target_price=EMPTY_VALUE; m_target_count=0;
     }

   bool SaveSnapshot(const VGBasketRecord &record,const VGStructuralMemory &memory,const VGCloseEvidence &proof)
     {
      if(!m_io_ok) return false;
      if(m_tester) return true;
      if(m_lock==INVALID_HANDLE || !VGSaveMemoryState(m_path,FILE_COMMON,m_memory_scope,m_memory_generation,record,memory,proof))
        { m_io_ok=false; MemoryStatus("STORAGE_FAILED"); return false; }
      return true;
     }

   bool Save()
     { return SaveSnapshot(m_record,m_memory,m_close_proof); }

   bool Load()
     {
      if(m_tester) return true;
      if(FileIsExist(m_path+".seal",FILE_COMMON) || FileIsExist(m_path+".seal.tmp",FILE_COMMON))
        {
         bool basket_valid=false;
         if(!VGLoadMemoryState(m_path,FILE_COMMON,m_memory_scope,m_memory_generation,m_record,m_memory,m_close_proof,basket_valid))
           {
            // Try only the previously sealed payload for known protective action.
            // Even a readable prior generation never authorizes fresh exposure here.
            VGMemorySeal prior;
            if(!basket_valid && VGReadMemorySeal(m_path+".seal",FILE_COMMON,m_memory_scope,prior))
               VGReadMemoryEnvelope(m_path,FILE_COMMON,prior,m_record,m_memory,m_close_proof,basket_valid);
            return false;
           }
         VGMemorySeal current;
         if(!VGReadMemorySeal(m_path+".seal",FILE_COMMON,m_memory_scope,current)) return false;
         const bool migrated=current.schema==9;
         if(migrated && !Save()) return false;
         if(vg_research.Enabled()) vg_research.Event("STATE_RESTORED",m_record.identity,0,
            "schema=10;migrated="+IntegerToString((int)migrated)+";phase="+EnumToString(m_record.phase));
         return true;
        }
      // An unsealed temporary file may contain an interrupted intent.
      if(FileIsExist(m_path+".tmp",FILE_COMMON)) return false;
      if(!FileIsExist(m_path,FILE_COMMON))
        {
         if(OwnOrders()) return false;
         for(int i=PositionsTotal()-1;i>=0;i--) if(PositionGetTicket(i)!=0 && OwnPosition()) return false;
         return Save();
        }
      const int handle=FileOpen(m_path,FILE_BIN|FILE_READ|FILE_COMMON);
      if(handle==INVALID_HANDLE) return false;
      VGBasketRecord stored;
      ZeroMemory(stored);
      const ulong size=FileSize(handle);
      bool valid=false;
      if(size==sizeof(stored))
         valid=FileReadStruct(handle,stored)==sizeof(stored) && VGValidateBasketRecord(stored);
      else if(size==sizeof(VGBasketRecordV7))
        {
         VGBasketRecordV7 old7;
         ZeroMemory(old7);
         if(FileReadStruct(handle,old7)==sizeof(old7))
           { valid=VGMigrateBasketV7(old7,stored); }
        }
      else if(size==sizeof(VGBasketRecordV6))
        {
         VGBasketRecordV6 old6;
         ZeroMemory(old6);
         if(FileReadStruct(handle,old6)==sizeof(old6))
           { valid=VGMigrateBasketV6(old6,stored); }
        }
      else if(size==sizeof(VGBasketRecordV5))
        {
         VGBasketRecordV5 old5;
         ZeroMemory(old5);
         if(FileReadStruct(handle,old5)==sizeof(old5))
           { valid=VGMigrateBasketV5(old5,stored); }
        }
      else
        {
         VGBasketRecordV4 old;
         ZeroMemory(old);
         if(size==sizeof(old) && FileReadStruct(handle,old)==sizeof(old))
           { valid=VGMigrateBasketV4(old,stored); }
        }
      FileClose(handle);
      if(!valid) return false;
      m_record=stored;
      if(m_record.identity>0) m_memory.last_identity=m_record.identity;
      if(vg_research.Enabled()) vg_research.Event("STATE_RESTORED",m_record.identity,0,"schema=10;migrated=1;phase="+EnumToString(m_record.phase));
      if(!Save())
        {
         // Preserve the decoded ownership and known stop in memory.
         m_record.phase=VG_RECOVERY;
         Status("RECOVERY REQUIRED: migration write failed");
        }
      return true;
     }

   int Known(const ulong id)
     {
      for(int i=0;i<m_record.member_count;i++) if(m_record.ids[i]==id) return i;
      return -1;
     }

   string EntryTag(const int level)
     {
      return StringFormat("VG%I64dL%d",m_record.identity,level);
     }

   bool OwnPosition()
     {
      return PositionGetString(POSITION_SYMBOL)==m_symbol &&
             (ulong)PositionGetInteger(POSITION_MAGIC)==m_config.magic;
     }

   bool OwnOrders()
     {
      for(int i=OrdersTotal()-1;i>=0;i--)
        {
         if(OrderGetTicket(i)==0) continue;
         if(OrderGetString(ORDER_SYMBOL)==m_symbol &&
            (ulong)OrderGetInteger(ORDER_MAGIC)==m_config.magic) return true;
        }
      return false;
     }

   void Recovery(const string reason)
     {
      m_record.phase=VG_RECOVERY;
      if(m_io_ok) Save();
      Status("RECOVERY REQUIRED: "+reason);
     }

   void Closing(const string reason,const MqlTick &tick)
     {
      bool proof_changed=false;
      if(m_record.planning_policy==ADAPTIVE_17 && m_live_count>0 && tick.time_msc>0 &&
         VGValidQuote(tick.bid,tick.ask) && tick.bid>0.0 && tick.ask>0.0)
        {
         const double quote=m_record.plan.direction==VG_BUY ? tick.bid : tick.ask;
         if(reason=="invalidation" && VGBoundaryReached(m_record.plan,quote) && m_close_proof.core.trigger_ms==0)
           {
            m_close_proof.core.origin=m_record.identity; m_close_proof.core.trigger_ms=tick.time_msc;
            m_close_proof.core.trigger_quote=quote; proof_changed=true;
           }
         else if(reason!="invalidation" && m_record.phase!=VG_CLOSING && m_close_proof.core.other_ms==0)
           { m_close_proof.core.origin=m_record.identity; m_close_proof.core.other_ms=tick.time_msc; proof_changed=true; }
        }
      if(m_record.phase!=VG_CLOSING)
        {
         if(vg_research.Enabled())
           {
            m_research_exit=reason;
            vg_research.Event("EXIT_TRIGGER",m_record.identity,0,reason);
            if(m_record.exit_policy==ADAPTIVE)
              {
               MqlTick at;
               double net=EMPTY_VALUE,floor_net=EMPTY_VALUE,quote=EMPTY_VALUE;
               long trigger_ms=0;
               if(SymbolInfoTick(m_symbol,at) && VGValidQuote(at.bid,at.ask))
                 {
                  trigger_ms=at.time_msc;
                  quote=(m_record.plan.direction==VG_BUY ? at.bid : at.ask);
                  if(m_reconciled && !m_dirty && !Project(quote,0.0,0.0,net)) net=EMPTY_VALUE;
                 }
               if(m_record.trailing_armed && m_reconciled && !m_dirty &&
                  !Project(m_record.trail_stop,0.0,0.0,floor_net)) floor_net=EMPTY_VALUE;
               vg_research.Event("EXECUTION_TRIGGER",m_record.identity,0,
                 StringFormat("trigger_ms=%I64d;reason=%s;quote=%s;net_est=%s;group_net_est=%s;desired=%s;cost_known=%d;remaining_lots=%s",
                   trigger_ms,reason,VGRNum(quote),VGRNum(net),VGRNum(floor_net),
                   VGRNum(m_record.profit_active ? m_record.profit_peak*m_record.profit_lock_percent/100.0 : EMPTY_VALUE),
                   (int)m_cost_known,VGRNum(Exposure())));
              }
           }
         m_record.phase=VG_CLOSING;
         Save();
        }
      else if(proof_changed) Save();
      m_add_baseline=false;
      Status("CLOSING: "+reason);
     }

   bool ExtendedPolicy()
     { return (m_record.phase==VG_FLAT ? m_config.planning_policy : m_record.planning_policy)==ADAPTIVE_17; }

   bool CostUsable()
     { return ExtendedPolicy() ? m_cost_quality!=VG_COST_UNAVAILABLE : m_cost_known; }

   double FutureLegCost()
     { return ExtendedPolicy() ? m_entry_cost+m_cost : 2.0*m_cost; }

   void EmitCostModel()
     {
      if(!vg_research.Enabled()) return;
      if(!ExtendedPolicy())
        {
         vg_research.Event("COST_MODEL",m_record.identity,0,
            "quality="+EnumToString(m_cost_quality)+";source="+m_cost_model_source+
            ";per_side_lot="+VGRNum(CostUsable() ? m_cost : EMPTY_VALUE)+
            ";as_of="+(m_have_cost_evidence ? IntegerToString((long)m_cost_evidence.as_of) : "NA"));
         return;
        }
      vg_research.Event("COST_MODEL",m_record.identity,0,
         "quality="+EnumToString(m_cost_quality)+";source="+m_cost_model_source+
         ";per_side_lot="+VGRNum(CostUsable() && m_entry_cost==m_cost ? m_cost : EMPTY_VALUE)+
         ";entry_per_lot="+VGRNum(CostUsable() ? m_entry_cost : EMPTY_VALUE)+
         ";exit_per_lot="+VGRNum(CostUsable() ? m_cost : EMPTY_VALUE)+
         ";entry_samples="+(m_cost_entry_samples>=0 ? IntegerToString(m_cost_entry_samples) : "NA")+
         ";exit_samples="+(m_cost_exit_samples>=0 ? IntegerToString(m_cost_exit_samples) : "NA")+
         ";as_of="+(m_tariff_applied ? IntegerToString((long)m_cost_evidence.as_of) : "NA"));
     }

   void RefreshCostModel(const datetime now)
     {
      m_cost_history_dirty=false;
      // Do not change the legacy history-only estimate contract.
      if(!ExtendedPolicy())
        {
         double estimate;
         if(VGEstimateCost(m_symbol,now,estimate)) { m_cost=estimate; m_cost_known=true; }
         m_entry_cost=m_cost;
         m_cost_quality=m_cost_known ? VG_COST_KNOWN : VG_COST_PROVISIONAL;
         return;
        }
      const VG_COST_QUALITY prior=m_cost_quality;
      const double previous=m_cost,previous_entry=m_entry_cost;
      const string old_source=m_cost_model_source;
      const int previous_entries=m_cost_entry_samples,previous_exits=m_cost_exit_samples;
      VGCostObservations obs;
      const bool valid=VGReadCostObservations(m_symbol,now,obs);
      double tariff_entry=0.0,tariff_exit=0.0;
      m_tariff_applied=valid && m_have_cost_evidence && VGCostEvidenceRates(m_cost_evidence,m_symbol,
         AccountInfoString(ACCOUNT_SERVER),AccountInfoString(ACCOUNT_CURRENCY),now,tariff_entry,tariff_exit);
      VGResolveCostModel(valid,obs,m_tariff_applied,tariff_entry,tariff_exit,
                        m_entry_cost,m_cost,m_cost_quality,m_cost_model_source);
      m_cost_entry_samples=valid ? obs.entry_samples : -1;
      m_cost_exit_samples=valid ? obs.exit_samples : -1;
      m_cost_known=m_cost_quality==VG_COST_KNOWN;
      m_last_cost_model=now;
      if(prior!=m_cost_quality || previous!=m_cost || previous_entry!=m_entry_cost || old_source!=m_cost_model_source)
        {
         m_add_baseline=false;
         m_remaining_stale=true;
        }
      if(prior!=m_cost_quality || previous!=m_cost || previous_entry!=m_entry_cost || old_source!=m_cost_model_source ||
         previous_entries!=m_cost_entry_samples || previous_exits!=m_cost_exit_samples) EmitCostModel();
     }

   void RefreshCosts()
     {
      m_net_known=true;
      m_deal_net=0.0;
      for(int i=0;i<m_record.member_count;i++)
        {
         double net=0.0,remaining=0.0;
         bool has_exit=false;
         if(!VGPositionLedger(m_record.ids[i],net,remaining,has_exit) ||
            MathAbs(remaining-m_record.volumes[i])>1e-8) m_net_known=false;
         else m_deal_net+=net;
        }
      m_net_known=m_net_known && VGValidNumber(m_deal_net);
      m_dirty=!m_net_known;
     }

   bool Project(const double exit_price,const double extra_volume,const double extra_price,double &net)
     {
      net=m_deal_net;
      if(!m_net_known || (ExtendedPolicy() && !CostUsable())) return false;
      for(int i=0;i<m_live_count;i++)
        {
         double gross;
         if(!VGProjectedProfit(m_symbol,m_record.plan.direction,m_live[i].volume,
                               m_live[i].price,exit_price,gross)) return false;
         net+=gross+m_live[i].swap-m_live[i].volume*m_cost;
        }
      if(extra_volume>0.0)
        {
         double gross;
         if(!VGProjectedProfit(m_symbol,m_record.plan.direction,extra_volume,extra_price,exit_price,gross))
            return false;
         net+=gross-extra_volume*FutureLegCost();
        }
      return VGValidNumber(net);
     }

   double Exposure()
     {
      double total=0.0;
      for(int i=0;i<m_live_count;i++) total+=m_live[i].volume;
      return total;
     }

   bool ObservedNet(double &floating,double &net)
     {
      floating=0.0;
      net=EMPTY_VALUE;
      if(!m_net_known || m_dirty || (ExtendedPolicy() && !CostUsable())) return false;
      for(int i=0;i<m_live_count;i++)
         floating+=m_live[i].profit+m_live[i].swap-m_live[i].volume*m_cost;
      net=m_deal_net+floating;
      return VGValidNumber(net);
     }

   void TrackMetrics(const MqlTick &tick)
     {
      if(m_record.phase==VG_FLAT || m_record.member_count==0) return;
      const double equity=AccountInfoDouble(ACCOUNT_EQUITY);
      const double margin=AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      if(VGValidNumber(equity))
        {
         if(!m_record.metrics_started)
           { m_record.peak_equity=equity; m_record.metrics_started=true; }
         m_record.peak_equity=MathMax(m_record.peak_equity,equity);
         m_record.drawdown=MathMax(m_record.drawdown,m_record.peak_equity-equity);
        }
      if(VGValidNumber(margin) && margin>0.0 &&
         (m_record.lowest_margin<=0.0 || margin<m_record.lowest_margin))
         m_record.lowest_margin=margin;
      m_record.peak_volume=MathMax(m_record.peak_volume,Exposure());
      double floating,net;
      if(ObservedNet(floating,net))
        {
         if(!m_record.net_metrics_started)
           { m_record.minimum_net=net; m_record.maximum_net=net; m_record.net_metrics_started=true; }
         m_record.minimum_net=MathMin(m_record.minimum_net,net);
         m_record.maximum_net=MathMax(m_record.maximum_net,net);
        }
      if(vg_research.Enabled())
        {
         double floating,net;
         const bool valid=ObservedNet(floating,net);
         vg_research.Net(m_record.identity,valid,net,Exposure());
        }
      // Bound telemetry writes. Any storage failure blocks new exposure;
      // trading intent, fill and protection state are persisted immediately.
      if(!m_tester && m_io_ok && tick.time>=m_metric_save+5)
        { m_metric_save=tick.time; Save(); }
     }

   // Deal ledger is exported only after the engine has finished reading it.
   // Position IDs and broker order/deal tickets are never written.
   void ResearchDeals()
     {
      if(!vg_research.Enabled()) return;
      for(int k=0;k<m_record.member_count;k++)
        {
         if(!HistorySelectByPosition(m_record.ids[k]))
           { vg_research.Event("DEAL_HISTORY_MISSING",m_record.identity,m_record.levels[k],""); continue; }
         for(int j=0;j<HistoryDealsTotal();j++)
           {
            const ulong deal=HistoryDealGetTicket(j);
            if(deal==0) continue;
            vg_research.Event("DEAL",m_record.identity,m_record.levels[k],
               StringFormat("member=%d;deal_ms=%I64d;entry=%d;type=%d;reason=%d;price=%s;volume=%s;profit=%s;commission=%s;fee=%s;swap=%s;sl=%s;tp=%s",
                 k+1,HistoryDealGetInteger(deal,DEAL_TIME_MSC),
                 (int)HistoryDealGetInteger(deal,DEAL_ENTRY),(int)HistoryDealGetInteger(deal,DEAL_TYPE),
                 (int)HistoryDealGetInteger(deal,DEAL_REASON),VGRNum(HistoryDealGetDouble(deal,DEAL_PRICE)),
                 VGRNum(HistoryDealGetDouble(deal,DEAL_VOLUME)),VGRNum(HistoryDealGetDouble(deal,DEAL_PROFIT)),
                 VGRNum(HistoryDealGetDouble(deal,DEAL_COMMISSION)),VGRNum(HistoryDealGetDouble(deal,DEAL_FEE)),
                 VGRNum(HistoryDealGetDouble(deal,DEAL_SWAP)),VGRNum(HistoryDealGetDouble(deal,DEAL_SL)),
                 VGRNum(HistoryDealGetDouble(deal,DEAL_TP))));
           }
        }
     }

   void ReportBasket()
     {
      if(!m_net_known || m_dirty) return;
      if(vg_research.Enabled())
        {
         ResearchDeals();
         const double initial=(m_record.initial_risk_known ? m_record.initial_risk : EMPTY_VALUE);
         const double budget=(VGNormalizedPolicy(m_record.planning_policy) ? m_record.risk_budget : EMPTY_VALUE);
         vg_research.Event("RISK_RESULT",m_record.identity,0,
            "policy="+EnumToString(m_record.planning_policy)+";net="+VGRNum(m_deal_net)+
            ";initial_risk="+VGRNum(initial)+";budget="+VGRNum(budget)+
            ";risk_definition="+(VGNormalizedPolicy(m_record.planning_policy) ? "SCENARIO_ENVELOPE" : "CONTIGUOUS_PREFLIGHT")+
            ";initial_cost_known="+IntegerToString((int)m_record.initial_cost_known)+
            ";planned_r="+VGRNum(VGRiskMultiple(m_deal_net,initial))+";budget_r="+VGRNum(VGRiskMultiple(m_deal_net,budget)));
         if(m_record.requested_policy==RECOVERY_EFFICIENT)
           {
            const double mfe=(m_record.net_metrics_started ? MathMax(0.0,m_record.maximum_net) : EMPTY_VALUE);
            vg_research.Event("GEOMETRY_RESULT",m_record.identity,0,
               StringFormat("requested=%s;effective=%s;rule=%s;prefer_multi=%d;fallback=%s;mask=%d;planned_entries=%d;planned_depth=%d;reached=%d;executed=%d;deepest=%d;net=%s;budget_r=%s;planned_r=%s;mfe=%s;capture=%s;giveback=%s;peak_lots=%s;selected_fill_ratio=%s",
                  EnumToString(m_record.requested_policy),EnumToString(m_record.planning_policy),
                  EnumToString(m_record.geometry_rule),(int)m_record.prefer_multi_entry,EnumToString(m_record.geometry_fallback),
                  VGPlanMask(m_record.plan),VGPlannedCount(m_record.plan),m_record.plan.depth,m_record.reached,m_record.executed,m_record.deepest,
                  VGRNum(m_deal_net),VGRNum(VGRiskMultiple(m_deal_net,budget)),VGRNum(VGRiskMultiple(m_deal_net,initial)),
                  VGRNum(mfe),VGRNum(VGRiskMultiple(m_deal_net,mfe)),
                  VGRNum(VGValidNumber(mfe) ? mfe-m_deal_net : EMPTY_VALUE),VGRNum(m_record.peak_volume),
                  VGRNum(VGRiskMultiple((double)m_record.executed,(double)VGPlannedCount(m_record.plan)))));
           }
         if(m_shadow_seen!=m_record.identity) vg_research.Event("SHADOW_NOT_STARTED",m_record.identity,0,"reason=no_observed_activation_opportunity");
         if(m_record.profit_active) vg_research.Event("PROFIT_PEAK",m_record.identity,0,
         "final=1;peak="+VGRNum(m_record.profit_peak)+";desired="+VGRNum(m_record.profit_peak*m_record.profit_lock_percent/100.0));
         vg_research.Closed(m_record.identity,m_record.plan.direction,VGInvalidation(m_record.plan),
                            m_deal_net,m_record.plan,m_record.reached,m_record.executed,
                            m_research_exit=="" ? "broker_or_external_see_deal_reason" : m_research_exit);
        }
      m_closed_count++;
      if(m_deal_net>0.0) m_winners++;
      m_closed_net+=m_deal_net;
      if(m_closed_count==1 || m_deal_net<m_worst_result) m_worst_result=m_deal_net;
      m_max_drawdown=MathMax(m_max_drawdown,m_record.drawdown);
      m_max_exposure=MathMax(m_max_exposure,m_record.peak_volume);
      if(!MQLInfoInteger(MQL_OPTIMIZATION))
         PrintFormat("VG BASKET | net=%.2f depth=%d/%d fills=%d peak_lots=%.8f min_net=%.2f max_net=%.2f account_dd=%.2f min_margin_pct=%.2f freeze_intervals=%d missed=%d planned_loss=%.2f planned_margin=%.2f",
                     m_deal_net,m_record.reached,m_record.plan.depth,m_record.executed,
                     m_record.peak_volume,m_record.minimum_net,m_record.maximum_net,m_record.drawdown,
                     m_record.lowest_margin,m_record.freeze_count,VGCountLevels(m_record.missed_mask),
                     m_record.planned_loss,m_record.planned_margin);
     }

   // Read-only monetary projection. Bracket a monotone basket's net BE
   // in favorable orientation and select the first nonnegative tick.
   bool DisplayBE(double &price,double &net)
     {
      price=EMPTY_VALUE; net=EMPTY_VALUE;
      if(m_live_count<=0 || !m_net_known || m_dirty) return false;
      const double tick=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE);
      if(tick<=0.0 || !VGValidNumber(tick)) return false;
      const int n=m_record.plan.ladder.count;
      if(n<2 || n>VG_MAX_PIVOTS) return false;
      const int dir=(int)m_record.plan.direction;
      double a=dir*m_record.plan.ladder.prices[dir>0 ? 0 : n-1];
      double b=dir*m_record.plan.ladder.prices[dir>0 ? n-1 : 0];
      double span=b-a,na,nb;
      if(span<=0.0 || !Project(dir*a,0.0,0.0,na) || !Project(dir*b,0.0,0.0,nb)) return false;
      for(int i=0;i<16 && (na>0.0 || nb<0.0);i++)
        {
         if(na>0.0)
           { a-=span; if(!Project(dir*a,0.0,0.0,na)) return false; }
         if(nb<0.0)
           { b+=span; if(!Project(dir*b,0.0,0.0,nb)) return false; }
         span*=2.0;
        }
      if(na>0.0 || nb<0.0) return false;
      double lo=MathFloor(a/tick),hi=MathCeil(b/tick);
      if(!VGValidNumber(lo) || !VGValidNumber(hi) ||
         MathAbs(lo)>9e15 || MathAbs(hi)>9e15) return false;
      for(int i=0;i<64 && hi-lo>1.0;i++)
        {
         const double mid=MathFloor(lo+(hi-lo)*0.5);
         double value;
         if(!Project(dir*mid*tick,0.0,0.0,value)) return false;
         if(value>=0.0) hi=mid;
         else lo=mid;
        }
      if(hi-lo>1.0) return false;
      price=dir*hi*tick;
      return Project(price,0.0,0.0,net) && net>=0.0;
     }

   bool FixedTarget(const double volume,const double entry,const int level,double &target)
     {
      target=EMPTY_VALUE;
      const int dir=(int)m_record.plan.direction;
      const int start=VGLevelIndex(m_record.plan,level);
      if(start<0) return false;
      for(int i=start+dir;i>=0 && i<m_record.plan.ladder.count;i+=dir)
        {
         const double p=m_record.plan.ladder.prices[i];
         // An already reached profitable reference may close at the current quote.
         double net;
         if(!Project(p,volume,entry,net)) return false;
         if(net>0.0)
           { target=p; return true; }
        }
      return false;
     }

   // Simulate each future structural fill using the real frozen references.
   // Actual open exposure is priced from real fills; only proposed legs are
   // hypothetical. Margin is a conservative sum without assumed hedge credits.
   bool SimNet(const VG_DIRECTION direction,const double exit_price,const double &volumes[],const double &entries[],
               const int count,double &net)
     {
      if(!Project(exit_price,0.0,0.0,net)) return false;
      for(int i=0;i<count;i++)
        {
         double gross;
         if(!VGProjectedProfit(m_symbol,direction,volumes[i],entries[i],exit_price,gross))
            return false;
         net+=gross-FutureLegCost()*volumes[i];
        }
      return VGValidNumber(net);
     }

   bool SimProfitableTarget(const VGPlan &plan,const int level,const double &volumes[],const double &entries[],
                            const int count)
     {
      const int dir=(int)plan.direction;
      const int entry=VGLevelIndex(plan,level);
      if(entry<0) return false;
      for(int i=entry+dir;i>=0 && i<plan.ladder.count;i+=dir)
        {
         double net;
         if(!SimNet(plan.direction,plan.ladder.prices[i],volumes,entries,count,net)) return false;
         if(net>0.0) return true;
        }
      return false;
     }

   double DirectionalAccountVolume(const VG_DIRECTION direction)
     {
      const long side=(direction==VG_BUY ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
      double total=0.0;
      for(int i=PositionsTotal()-1;i>=0;i--)
         if(PositionGetTicket(i)!=0 && PositionGetString(POSITION_SYMBOL)==m_symbol &&
            PositionGetInteger(POSITION_TYPE)==side)
            total+=PositionGetDouble(POSITION_VOLUME);
      for(int i=OrdersTotal()-1;i>=0;i--)
        {
         if(OrderGetTicket(i)==0 || OrderGetString(ORDER_SYMBOL)!=m_symbol) continue;
         const long kind=OrderGetInteger(ORDER_TYPE);
         const bool buy=(kind==ORDER_TYPE_BUY || kind==ORDER_TYPE_BUY_LIMIT ||
                         kind==ORDER_TYPE_BUY_STOP || kind==ORDER_TYPE_BUY_STOP_LIMIT);
         const bool sell=(kind==ORDER_TYPE_SELL || kind==ORDER_TYPE_SELL_LIMIT ||
                          kind==ORDER_TYPE_SELL_STOP || kind==ORDER_TYPE_SELL_STOP_LIMIT);
         if(direction==VG_BUY ? buy : sell) total+=OrderGetDouble(ORDER_VOLUME_CURRENT);
        }
      return total;
     }

   void PlanningContext(const MqlTick &tick,const VG_DIRECTION dir,VGPlanningContext &c)
     {
      ZeroMemory(c);
      c.tick=tick; c.base=m_base; c.minimum=m_min; c.maximum=m_max; c.step=m_step;
      c.cost=m_cost; c.entry_cost=m_entry_cost; c.costs_known=CostUsable();
      c.ledger=m_deal_net; c.ledger_known=m_net_known && m_reconciled && !m_dirty;
      c.live_count=m_live_count; c.executed=m_record.executed;
      c.fixed_max=m_config.fixed_tp_max; c.recovery_offset=m_config.recovery_offset;
      c.adaptive17=(m_record.phase==VG_FLAT ? m_config.planning_policy : m_record.planning_policy)==ADAPTIVE_17;
      if(m_record.phase!=VG_FLAT)
        { c.base=m_record.base_lot; c.fixed_max=m_record.fixed_tp_max; c.recovery_offset=m_record.recovery_offset; }
      // A new provisional basket uses the broker minimum, including the
      // pre-send recheck of its frozen intent. Never change configured base
      // or historical state layout: the actual pending/fill volume is durable.
      c.cost_bootstrap=c.adaptive17 && (m_cost_quality!=VG_COST_KNOWN ||
         (m_record.phase==VG_OPENING && m_record.initial_cost_quality==VG_COST_PROVISIONAL));
      if(c.cost_bootstrap) c.base=m_min;
      c.free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      c.account_volume=DirectionalAccountVolume(dir);
      c.volume_limit=SymbolInfoDouble(m_symbol,SYMBOL_VOLUME_LIMIT);
      c.tick_size=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE);
      for(int i=0;i<m_live_count;i++) c.live[i]=m_live[i];
     }

   void ResearchCandidate(const VGPlanResult &r,const double budget,const string scope)
     {
      if(!vg_research.Enabled()) return;
      vg_research.Event("PLAN_CANDIDATE",0,r.plan.depth,
         StringFormat("opportunity=%I64d;scope=%s;status=%s;reason=%s;boundary=%s;expected=%d;visited=%d;valued=%d;unvisited=%d;complete=%d;loss=%s;visited_loss=%s;margin=%s;peak_lots=%s;utilization=%s;rbr=%s;rbr_count=%d;budget=%s;cost_known=%d",
            m_opportunity,scope,EnumToString(r.status),r.reason,VGRNum(VGInvalidation(r.plan)),
            r.expected,r.visited,r.valued,r.expected-r.visited,(int)r.complete,
            VGRNum(r.complete ? r.loss : EMPTY_VALUE),VGRNum(r.valued>0 ? r.loss : EMPTY_VALUE),
            VGRNum(r.complete ? r.margin : EMPTY_VALUE),VGRNum(r.complete ? r.peak_lots : EMPTY_VALUE),
            VGRNum(r.complete && budget>0.0 ? r.loss/budget : EMPTY_VALUE),
            VGRNum(r.complete && r.rbr_count==r.expected ? r.rbr : EMPTY_VALUE),r.rbr_count,
            VGRNum(budget>0.0 ? budget : EMPTY_VALUE),(int)m_cost_known));
     }

   string ResearchGeometryFrontier(const VGPlanResult &all[],const int count,const int pool,const bool spacing)
     {
      string masks="";
      for(int i=0;i<count;i++)
         if(VGGeometryOnFrontier(all,count,i,pool,spacing))
            masks+=(masks=="" ? "" : "|")+IntegerToString(VGPlanMask(all[i].plan));
      return masks;
     }

   void ResearchGeometries(CVGPlanningMarket &market,const VGPlanningContext &context,
                           const VGPivotLadder &ladder,const VGEntrySignal &signal,const double budget,
                           const VGPlanResult &all[],const int count,const bool ready,
                           const bool normalized_evaluated,const bool normalized_feasible,
                           const VGPlanResult &normalized_selected)
     {
      if(!vg_research.Enabled()) return;
      for(int i=0;i<count;i++)
        {
         VGPlanResult c=all[i];
         vg_research.Event("GEOMETRY_CANDIDATE",0,c.plan.depth,
            StringFormat("opportunity=%I64d;mask=%d;depth=%d;entries=%d;boundary=%s;status=%s;reason=%s;expected=%d;visited=%d;valued=%d;complete=%d;metrics_complete=%d;loss=%s;rbr=%s;nrd=%s;coverage=%s;nsc=%s;ase=%s;peak_lots=%s;budget=%s;cost_known=%d",
               m_opportunity,VGPlanMask(c.plan),c.plan.depth,VGPlannedCount(c.plan),VGRNum(VGInvalidation(c.plan)),
               EnumToString(c.status),c.reason,c.expected,c.visited,c.valued,(int)c.complete,(int)c.geometry_metrics_complete,
               VGRNum(c.complete ? c.loss : EMPTY_VALUE),VGRNum(c.complete && c.rbr_count==c.expected ? c.rbr : EMPTY_VALUE),
               VGRNum(c.complete && c.nrd_count==c.expected ? c.nrd : EMPTY_VALUE),VGRNum(c.coverage),VGRNum(c.nsc),
               VGRNum(c.ase),VGRNum(c.complete ? c.peak_lots : EMPTY_VALUE),VGRNum(budget),(int)m_cost_known));
        }
      bool evaluated=normalized_evaluated,feasible=normalized_feasible;
      VGPlanResult fallback_plan; ZeroMemory(fallback_plan);
      if(normalized_feasible) fallback_plan=normalized_selected;
      bool multi_feasible=false;
      for(int i=0;i<count;i++)
         if(VGGeometryFinanciallyFeasible(all[i]) && VGPlannedCount(all[i].plan)>1) multi_feasible=true;
      for(int rule=RECOVERY_FIRST;rule<=COVERAGE_FIRST;rule++)
         for(int pref=0;pref<=1;pref++)
           {
            const VG_GEOMETRY_RULE method=(VG_GEOMETRY_RULE)rule;
            const bool prefer=(pref!=0);
            bool fallback=false;
            const int chosen=(ready ? VGSelectGeometry(all,count,method,prefer,fallback) : -1);
            const int pool=(prefer ? (multi_feasible ? 2 : 1) : 0);
            const string main_frontier=(method==SPACING_FIRST ?
               ResearchGeometryFrontier(all,count,2,true) : ResearchGeometryFrontier(all,count,pool,false));
            const string singleton_frontier=(method==SPACING_FIRST ?
               ResearchGeometryFrontier(all,count,1,false) : "");
            const bool needs_fallback=(!ready || fallback);
            if(needs_fallback && !evaluated)
              {
               VGPlanResult candidates[VG_MAX_PIVOTS]; int depth;
               feasible=VGSelectRiskPlan(market,context,ladder,signal,m_config,budget,false,candidates,fallback_plan,depth);
               evaluated=true;
              }
            const bool used_fallback=needs_fallback && feasible;
            const int mask=(chosen>=0 ? VGPlanMask(all[chosen].plan) : (used_fallback ? VGPlanMask(fallback_plan.plan) : 0));
            vg_research.Event("GEOMETRY_FRONTIER",0,0,
               StringFormat("opportunity=%I64d;rule=%s;prefer_multi=%d;pool=%d;frontier=%s;singleton_frontier=%s;selected_mask=%d;status=%s;effective=%s;fallback=%s",
                  m_opportunity,EnumToString(method),pref,pool,main_frontier,singleton_frontier,mask,
                  (chosen>=0 || used_fallback ? "FEASIBLE" : "REJECTED"),
                  (chosen>=0 ? "RECOVERY_EFFICIENT" : (used_fallback ? "RISK_NORMALIZED" : "NA")),
                  (!ready ? "VOLATILITY" : (fallback ? "METRICS" : "NONE"))));
           }
     }

   void ResearchPlanningReject(const string reason)
     {
      if(vg_research.Enabled())
         vg_research.Event("PLAN_REJECTED",0,0,StringFormat("opportunity=%I64d;reason=%s",m_opportunity,reason));
     }

   void ResearchRiskState(const double prior_risk)
     {
      if(!vg_research.Enabled()) return;
      const string state=(!VGValidNumber(m_actual_risk) ? "UNKNOWN" : (m_risk_overrun ? "OVERRUN" : "WITHIN_BUDGET"));
      const string key=state+IntegerToString((int)m_cost_known)+VGRNum(m_cost)+VGRNum(m_entry_cost)+EnumToString(m_cost_quality);
      if(key==m_risk_state) return;
      m_risk_state=key;
      vg_research.Event("RISK_OVERRUN",m_record.identity,0,
         "state="+state+";prior_risk="+VGRNum(prior_risk)+";actual_risk="+VGRNum(m_actual_risk)+";budget="+VGRNum(m_record.risk_budget)+
         ";cost_known="+IntegerToString((int)m_cost_known)+";cost_per_lot="+VGRNum(CostUsable() && m_entry_cost==m_cost ? m_cost : EMPTY_VALUE)+
         (ExtendedPolicy() ? ";entry_per_lot="+VGRNum(CostUsable() ? m_entry_cost : EMPTY_VALUE)+
          ";exit_per_lot="+VGRNum(CostUsable() ? m_cost : EMPTY_VALUE) : ""));
     }

   bool RefreshActualRisk(const MqlTick &tick)
     {
      if(!VGNormalizedPolicy(m_record.planning_policy)) return true;
      double net;
      const double prior_risk=m_actual_risk;
      m_actual_risk=EMPTY_VALUE; m_risk_ms=tick.time_msc;
      if(!m_reconciled || m_dirty || !m_net_known || m_live_count<=0 || m_record.plan.depth<1 ||
         m_record.plan.invalidation_index<0 || m_record.plan.invalidation_index>=m_record.plan.ladder.count ||
         !Project(VGInvalidation(m_record.plan),0.0,0.0,net))
        { m_risk_overrun=false; ResearchRiskState(prior_risk); return false; }
      m_actual_risk=MathMax(0.0,-net);
      if(m_record.reservation_known && m_actual_risk>m_record.reserved_risk)
        {
         m_record.reserved_risk=m_actual_risk;
         if(vg_research.Enabled()) vg_research.Event("RISK_RESERVED",m_record.identity,0,"source=ACTUAL_EXPOSURE;reserved="+VGRNum(m_record.reserved_risk));
         if(!Save()) { Recovery("cannot persist revised reservation"); return false; }
        }
      m_risk_overrun=m_actual_risk>m_record.risk_budget;
      ResearchRiskState(prior_risk);
      return !m_risk_overrun;
     }

   bool MonetaryBoundary(const double quote,double &net)
     {
      if(m_record.loss_cap<=0.0) return false;
      if(VGNormalizedPolicy(m_record.planning_policy) && (!m_reconciled || m_dirty || !m_net_known)) return false;
      bool projected=Project(quote,0.0,0.0,net);
      if(!projected && ExtendedPolicy() && m_cost_quality==VG_COST_UNAVAILABLE && m_reconciled && !m_dirty && m_net_known)
        {
         net=m_deal_net; projected=true;
         for(int i=0;i<m_live_count;i++)
           {
            double gross;
            if(!VGValidNumber(m_live[i].swap) || !VGProjectedProfit(m_symbol,m_record.plan.direction,m_live[i].volume,m_live[i].price,quote,gross))
              { projected=false; break; }
            net+=gross+m_live[i].swap;
           }
         projected=projected && VGValidNumber(net);
        }
      const bool reached=projected && net<=-m_record.loss_cap;
      if(reached && VGNormalizedPolicy(m_record.planning_policy) && vg_research.Enabled())
         vg_research.Event("RISK_BUDGET_EXIT",m_record.identity,0,
            "net_est="+VGRNum(net)+";budget="+VGRNum(m_record.risk_budget)+";quote="+VGRNum(quote)+
            ";cost_known="+IntegerToString((int)m_cost_known));
      return reached;
     }

   bool ResearchReject(const string reason,const int level,const bool trace=true)
     {
      if(trace && vg_research.Enabled()) vg_research.Event("PREFLIGHT_REJECT",m_record.identity,level,reason);
      return false;
     }

   bool PreflightPlan(const VGPlan &plan,const double base,const int recovery_offset,const int fixed_max,
                      const int executed,const double cap,const MqlTick &tick,const int first_level,
                      const double actual_quote,const double account_volume,const double volume_limit,
                      const double free_margin,const bool trace,double &candidate_volume,
                      double &planned_loss,double &planned_margin)
     {
      candidate_volume=0.0;
      planned_loss=0.0;
      planned_margin=0.0;
      if(!m_net_known || first_level<1 || first_level>plan.depth ||
         !VGValidNumber(actual_quote)) return ResearchReject("INVALID_INPUT_OR_LEDGER",first_level,trace);
      double volumes[VG_MAX_PIVOTS],entries[VG_MAX_PIVOTS];
      int count=0;
      double total_volume=account_volume;
      const double invalidation=VGInvalidation(plan);
      const double current_exit=(plan.direction==VG_BUY ? tick.bid : tick.ask);
      const double spread=tick.ask-tick.bid;
      double current_net;
      if(!Project(current_exit,0.0,0.0,current_net) ||
         !VGValidNumber(free_margin) || free_margin<0.0 || spread<0.0) return ResearchReject("INVALID_QUOTE_MARGIN_OR_PROJECTION",first_level,trace);
      for(int level=first_level;level<=plan.depth;level++)
        {
         const double entry=(level==first_level ? actual_quote :
                            plan.ladder.prices[VGLevelIndex(plan,level)]);
         MqlTick projected_tick=tick;
         if(plan.direction==VG_BUY)
           { projected_tick.ask=entry; projected_tick.bid=entry-spread; }
         else
           { projected_tick.bid=entry; projected_tick.ask=entry+spread; }
         if(!VGStopValid(m_symbol,plan.direction,projected_tick,invalidation)) return ResearchReject("BROKER_STOP_DISTANCE",level,trace);
         double volume=base;
         if(level>1)
           {
            const int recovery=VGRecoveryIndex(plan,level,recovery_offset);
            if(recovery<0) return ResearchReject("RECOVERY_REFERENCE_MISSING",level,trace);
            const double target=plan.ladder.prices[recovery];
            double existing,profit;
            if(!SimNet(plan.direction,target,volumes,entries,count,existing) ||
               !VGProjectedProfit(m_symbol,plan.direction,base,entry,target,profit))
               return ResearchReject("RECOVERY_PROJECTION_FAILED",level,trace);
            const double gain=profit/base-FutureLegCost();
            if(trace && vg_research.Enabled()) vg_research.Event("RECOVERY_MATH",m_record.identity,level,
               "target="+VGRNum(target)+";entry="+VGRNum(entry)+";existing_net="+VGRNum(existing)+
               ";gain_per_lot="+VGRNum(gain)+";base="+VGRNum(base)+
               ";required="+VGRNum(gain>0.0 ? MathMax(base,MathMax(0.0,-existing/gain)) : EMPTY_VALUE));
            if(!VGRecoveryVolume(existing,gain,base,m_min,m_max,m_step,volume))
               return ResearchReject(gain<=0.0 ? "NONPOSITIVE_RECOVERY_GAIN" : "RECOVERY_VOLUME_INVALID",level,trace);
            double verified;
            if(!VGProjectedProfit(m_symbol,plan.direction,volume,entry,target,verified) ||
               existing+verified-FutureLegCost()*volume<-1e-8) return ResearchReject("ROUNDED_TARGET_NOT_RECOVERED",level,trace);
           }
         if(level==first_level) candidate_volume=volume;
         volumes[count]=volume; entries[count]=entry; count++;
         total_volume+=volume;
         if(volume_limit>0.0 && total_volume>volume_limit+1e-9) return ResearchReject("DIRECTIONAL_VOLUME_LIMIT",level,trace);
         double margin=0.0;
         if(!OrderCalcMargin(VGOrderType(plan.direction),m_symbol,volume,entry,margin) ||
            !VGValidNumber(margin) || margin<0.0) return ResearchReject("MARGIN_CALC_FAILED",level,trace);
         planned_margin+=margin;
         if(planned_margin>free_margin || !VGValidNumber(planned_margin)) return ResearchReject("FREE_MARGIN",level,trace);
         double net;
         if(!SimNet(plan.direction,invalidation,volumes,entries,count,net)) return ResearchReject("INVALIDATION_PROJECTION_FAILED",level,trace);
         if(!VGWithinLossCap(net,cap)) return ResearchReject("MONETARY_CAP",level,trace);
         // Existing equity already includes live exposure; account for its
         // projected incremental deterioration plus new margin, without
         // assuming hedge credits or a guaranteed stop fill.
         if(planned_margin+MathMax(0.0,current_net-net)>free_margin) return ResearchReject("PROJECTED_EQUITY_MARGIN",level,trace);
         planned_loss=MathMax(planned_loss,MathMax(0.0,-net));
         if(executed+count<=fixed_max &&
            !SimProfitableTarget(plan,level,volumes,entries,count)) return ResearchReject("NO_PROFITABLE_FIXED_TP",level,trace);
         if(trace && vg_research.Enabled()) vg_research.Event("PLAN_LEG",m_record.identity,level,
            "entry="+VGRNum(entry)+";lots="+VGRNum(volume)+";loss="+VGRNum(planned_loss)+
            ";margin="+VGRNum(planned_margin)+";free_margin="+VGRNum(free_margin)+
            ";invalidation_net="+VGRNum(net)+";cost_per_lot="+VGRNum(m_cost)+";cost_known="+IntegerToString((int)m_cost_known));
        }
      return candidate_volume>0.0;
     }

   bool Preflight(const MqlTick &tick,const int first_level,const double actual_quote,double &candidate_volume,
                  double &planned_loss,double &planned_margin)
     {
      const double account_volume=DirectionalAccountVolume(m_record.plan.direction);
      const double volume_limit=SymbolInfoDouble(m_symbol,SYMBOL_VOLUME_LIMIT);
      const double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      return PreflightPlan(m_record.plan,m_record.base_lot,m_record.recovery_offset,m_record.fixed_tp_max,
                  m_record.executed,m_record.loss_cap,tick,first_level,actual_quote,account_volume,
                  volume_limit,free_margin,true,candidate_volume,planned_loss,planned_margin);
     }

   void ResearchAlternatives(const MqlTick &tick,const VGEntrySignal &signal,const VGPivotLadder &ladder,
                             const VGPlanningContext &context,const double equity)
     {
      if(!vg_research.Enabled()) return;
      // Observations never select or modify the operational basket.
      CVGPlanningMarket market; market.symbol=m_symbol;
      VGPlanResult all[VG_MAX_PIVOTS],selected;
      int structural;
      VGSelectRiskPlan(market,context,ladder,signal,m_config,0.0,true,all,selected,structural);
      int invalid=0;
      for(int i=0;i<VG_MAX_PIVOTS;i++)
         if(all[i].status!=VG_PLAN_UNAVAILABLE)
           {
            ResearchCandidate(all[i],0.0,"COUNTERFACTUAL");
            if(all[i].status==VG_PLAN_INVALID) invalid++;
           }
      double percentages[5]={1.0,2.0,4.0,8.0,0.0};
      percentages[4]=m_config.grid_risk_percent;
      const int n=(VGNormalizedPolicy(m_config.planning_policy) ? 5 : 4);
      for(int i=0;i<n;i++)
        {
         double budget;
         const bool known=VGRiskBudget(equity,percentages[i],m_config.loss_cap,budget);
         const int depth=(known ? VGCounterfactualDepth(all,budget) : -1);
         vg_research.Event("PLAN_COUNTERFACTUAL",0,0,
            StringFormat("opportunity=%I64d;policy=RISK_NORMALIZED;percent=%s;budget=%s;depth=%d;structural_max=%d;invalid_candidates=%d;status=%s",
               m_opportunity,VGRNum(percentages[i]),VGRNum(known ? budget : EMPTY_VALUE),depth,structural,invalid,
               (!known ? "UNAVAILABLE" : (depth>0 ? "FEASIBLE" : (invalid>0 ? "NO_VERIFIED_CANDIDATE" : "REJECTED")))));
        }
      VGPlan legacy;
      double v=0.0,l=0.0,m=0.0;
      const bool structural_ok=VGBuildPlan(ladder,signal,m_config,legacy);
      const bool feasible=structural_ok && !VGBoundaryReached(legacy,signal.direction==VG_BUY ? tick.bid : tick.ask) &&
         PreflightPlan(legacy,m_base,m_config.recovery_offset,m_config.fixed_tp_max,0,m_config.loss_cap,
                       tick,1,signal.quote,context.account_volume,context.volume_limit,context.free_margin,false,v,l,m);
      vg_research.Event("PLAN_COUNTERFACTUAL",0,0,
         StringFormat("opportunity=%I64d;policy=LEGACY_PLAN;depth=%d;structural_max=%d;status=%s;loss=%s",
            m_opportunity,feasible ? legacy.depth : 0,structural_ok ? legacy.depth : 0,
            feasible ? "FEASIBLE" : "REJECTED",VGRNum(feasible ? l : EMPTY_VALUE)));
     }

   bool TerminalOrder(const ulong ticket)
     {
      if(ticket==0 || OrderSelect(ticket) || !HistoryOrderSelect(ticket)) return false;
      const long state=HistoryOrderGetInteger(ticket,ORDER_STATE);
      return state==ORDER_STATE_FILLED || state==ORDER_STATE_CANCELED ||
             state==ORDER_STATE_REJECTED || state==ORDER_STATE_EXPIRED;
     }

   // History recovery is scoped to the durable intent. Discover a broker
   // order only by its exact unique tag, symbol, magic and order side.
   bool DiscoverPendingOrder(const MqlTick &tick)
     {
      if(m_record.pending_level<=0 || m_record.pending_order!=0) return false;
      if(m_record.pending_deal!=0 && HistoryDealSelect(m_record.pending_deal))
        {
         const ulong order=(ulong)HistoryDealGetInteger(m_record.pending_deal,DEAL_ORDER);
         if(order>0) { m_record.pending_order=order; return true; }
        }
      if(m_record.pending_time<=0 || !HistorySelect(m_record.pending_time,tick.time)) return false;
      ulong match=0;
      for(int i=0;i<HistoryOrdersTotal();i++)
        {
         const ulong order=HistoryOrderGetTicket(i);
         if(order==0 || HistoryOrderGetString(order,ORDER_SYMBOL)!=m_symbol ||
            (ulong)HistoryOrderGetInteger(order,ORDER_MAGIC)!=m_config.magic ||
            HistoryOrderGetInteger(order,ORDER_TYPE)!=(long)VGOrderType(m_record.plan.direction) ||
            HistoryOrderGetString(order,ORDER_COMMENT)!=EntryTag(m_record.pending_level)) continue;
         if(match!=0 && match!=order) return false;
         match=order;
        }
      if(match==0) return false;
      m_record.pending_order=match;
      return true;
     }

   bool RegisterConfirmedLevel(const int level)
     {
      const int previous=m_record.deepest;
      if(!VGRegisterLevel(m_record.plan,level,m_record.filled_mask,m_record.deepest)) return false;
      m_record.executed=VGCountLevels(m_record.filled_mask);
      m_record.reached=(int)MathMax(m_record.reached,m_record.deepest);
      if(!m_record.trailing_armed) m_record.trail_reached=-1;
      if(m_record.planning_policy==ADAPTIVE_17 && m_record.deepest>previous)
        {
         int retired=0;
         for(int i=previous+1;i<m_record.deepest;i++)
           if(VGLevelSelected(m_record.plan,i) && (m_record.filled_mask&(1<<(i-1)))==0) retired|=1<<(i-1);
         if(vg_research.Enabled())
           {
            vg_research.Event("ENTRY_CONFIRMED",m_record.identity,level,"filled_mask="+IntegerToString(m_record.filled_mask)+
                ";deepest="+IntegerToString(m_record.deepest));
            if(retired!=0) vg_research.Event("ADDITION_RETIRED",m_record.identity,level,"mask="+IntegerToString(retired)+";reason=DEEPER_CONFIRMED_FILL");
           }
        }
      return true;
     }

   // A position may have opened and hit its server SL between two ticks.
   // Recover its identifier from actual entry deals even if already flat.
   bool RecoverPendingDeals(const MqlTick &tick,bool &unexpected,bool &changed)
     {
      if(m_record.pending_order==0 || m_record.pending_time<=0 ||
         !HistorySelect(m_record.pending_time,tick.time)) return false;
      ulong ids[VG_MAX_MEMBERS];
      int n=0;
      double filled_volume=0.0;
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         const ulong deal=HistoryDealGetTicket(i);
         if(deal==0 || (ulong)HistoryDealGetInteger(deal,DEAL_ORDER)!=m_record.pending_order ||
            HistoryDealGetInteger(deal,DEAL_ENTRY)!=DEAL_ENTRY_IN ||
            HistoryDealGetString(deal,DEAL_SYMBOL)!=m_symbol ||
            (ulong)HistoryDealGetInteger(deal,DEAL_MAGIC)!=m_config.magic) continue;
         const ulong id=(ulong)HistoryDealGetInteger(deal,DEAL_POSITION_ID);
         if(id==0) return false;
         filled_volume+=HistoryDealGetDouble(deal,DEAL_VOLUME);
         bool duplicate=false;
         for(int j=0;j<n;j++) if(ids[j]==id) duplicate=true;
         if(!duplicate)
           {
            if(n>=VG_MAX_MEMBERS) return false;
            ids[n++]=id;
           }
        }
      if(!HistoryOrderSelect(m_record.pending_order)) return false;
      const double ordered=HistoryOrderGetDouble(m_record.pending_order,ORDER_VOLUME_INITIAL);
      if(m_record.planning_policy==ADAPTIVE_17 &&
         (!VGValidNumber(m_record.pending_volume) || MathAbs(ordered-m_record.pending_volume)>1e-8)) return false;
      const double expected=ordered-HistoryOrderGetDouble(m_record.pending_order,ORDER_VOLUME_CURRENT);
      if(MathAbs(filled_volume-expected)>1e-8) return false;
      for(int i=0;i<n;i++)
        {
         const int k=Known(ids[i]);
         double net,remaining;
         bool has_exit;
         if(!VGPositionLedger(ids[i],net,remaining,has_exit)) return false;
         if(k>=0)
           {
            if(MathAbs(m_record.volumes[k]-remaining)>1e-8) return false;
            if(has_exit && m_record.phase!=VG_CLOSING) unexpected=true;
            continue;
           }
         // Newly discovered non-live exposure is safe to register only when
         // the full exit is proven. Otherwise wait for the position snapshot.
         if(remaining>1e-8 || !has_exit || m_record.member_count>=VG_MAX_MEMBERS) return false;
         const int at=m_record.member_count++;
         m_record.ids[at]=ids[i];
         m_record.volumes[at]=0.0;
         m_record.levels[at]=m_record.pending_level;
         unexpected=true;
         changed=true;
        }
      if(n>0)
        {
         if(RegisterConfirmedLevel(m_record.pending_level)) changed=true;
         if(m_record.phase==VG_OPENING) m_record.phase=VG_ACTIVE;
        }
      return true;
     }

   bool MatchesPending(const ulong identifier)
     {
      if(m_record.pending_level<=0) return false;
      if(PositionGetString(POSITION_COMMENT)==EntryTag(m_record.pending_level)) return true;
      if(m_record.pending_order==0 || !HistorySelectByPosition(identifier)) return false;
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         const ulong deal=HistoryDealGetTicket(i);
         if(deal!=0 && HistoryDealGetInteger(deal,DEAL_ENTRY)==DEAL_ENTRY_IN &&
            (ulong)HistoryDealGetInteger(deal,DEAL_ORDER)==m_record.pending_order) return true;
        }
      return false;
     }

   bool StrategyCeiling(double &ceiling)
     {
      return VGAdaptiveBudget(AccountInfoDouble(ACCOUNT_BALANCE),AccountInfoDouble(ACCOUNT_EQUITY),
                              m_config.account_risk_percent,0.0,ceiling);
     }

   bool ReservationAllows(const double required)
     {
      double ceiling;
      return VGValidNumber(required) && required>=0.0 && StrategyCeiling(ceiling) && required<=ceiling;
     }

   bool RecheckAddition(const MqlTick &decision,const MqlTick &fresh,const int level,const bool permission)
     {
      if(level==1 || m_record.planning_policy!=ADAPTIVE_17) return true;
      return permission && m_record.phase==VG_ACTIVE && !m_record.trailing_armed && !m_record.recovery_only &&
             m_io_ok && m_reconciled && !m_dirty && m_net_known && m_config_matches && m_cost_quality==VG_COST_KNOWN &&
             m_record.reservation_known && (m_record.pending_level==0 || m_record.pending_level==level) &&
             VGAdditionQuoteCurrent(decision,fresh) &&
             SeriesInfoInteger(m_symbol,PERIOD_M1,SERIES_SYNCHRONIZED) &&
             (datetime)SeriesInfoInteger(m_symbol,PERIOD_M1,SERIES_LASTBAR_DATE)==VGAnchor(fresh.time,PERIOD_M1) &&
             SeriesInfoInteger(m_symbol,m_config.pivot_tf,SERIES_SYNCHRONIZED) &&
             (datetime)SeriesInfoInteger(m_symbol,m_config.pivot_tf,SERIES_LASTBAR_DATE)==VGAnchor(fresh.time,m_config.pivot_tf) &&
             !VGBoundaryReached(m_record.plan,m_record.plan.direction==VG_BUY ? fresh.bid : fresh.ask);
     }

   bool SendEntry(const MqlTick &tick,const int level,const double volume,const bool addition_permission=false)
     {
      if(!VGLevelSelected(m_record.plan,level)) return ResearchReject("EXCLUDED_ENTRY",level);
      if(level==1 && m_record.planning_policy==ADAPTIVE_17 &&
         VGMemoryBlocked(m_memory,m_record.plan.direction,m_record.plan.ladder.prices[m_record.plan.start]))
         return ResearchReject("STRUCTURAL_MEMORY",level);
      if(!m_io_ok || !VGTradeAllowed() || OwnOrders() || m_record.pending_level>0) return ResearchReject("ENTRY_PERMISSION_OR_PENDING",level);
      // Re-read executable quote and account capacity immediately before send.
      // A changed quote invalidates this decision; the next opportunity must cross afresh.
      MqlTick fresh;
      if(!ExecutionQuote(tick,fresh) || fresh.bid!=tick.bid || fresh.ask!=tick.ask ||
         !m_record.reservation_known || !ReservationAllows(m_record.reserved_risk) ||
         !RecheckAddition(tick,fresh,level,addition_permission))
        { PauseAdds(); return ResearchReject("FRESH_QUOTE_OR_STRATEGY_CAP",level); }
      if(m_record.planning_policy==ADAPTIVE_17)
        {
         VGPlanningContext context; PlanningContext(fresh,m_record.plan.direction,context);
         CVGPlanningMarket market; market.symbol=m_symbol;
         VGPlanResult check;
         if(!VGEvaluatePlan(market,context,m_record.plan,level,m_record.risk_budget,false,check) ||
            !check.complete || MathAbs(check.next_volume-volume)>1e-9 || !ReservationAllows(check.loss))
           { PauseAdds(); return ResearchReject("FRESH_PLAN_REVALIDATION",level); }
         m_record.reserved_risk=MathMax(m_record.reserved_risk,check.loss);
         m_record.planned_loss=check.loss; m_record.planned_margin=check.margin;
        }
      const double stop=VGInvalidation(m_record.plan);
      if(!VGStopValid(m_symbol,m_record.plan.direction,fresh,stop))
        { Status("ENTRY BLOCKED: invalid broker protection"); return false; }
      MqlTradeRequest req;
      MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action=TRADE_ACTION_DEAL;
      req.symbol=m_symbol;
      req.magic=m_config.magic;
      req.type=VGOrderType(m_record.plan.direction);
      req.volume=volume;
      req.price=(req.type==ORDER_TYPE_BUY ? tick.ask : tick.bid);
      req.sl=stop;
      req.deviation=10;
      req.comment=EntryTag(level);
      if(!VGFilling(m_symbol,req.type_filling) || !VGCheckRequest(req)) return ResearchReject("FILLING_OR_ORDER_CHECK",level);
      m_record.pending_level=level;
      m_record.pending_volume=req.volume; m_record.pending_price=req.price;
      m_record.pending_order=0;
      m_record.pending_retcode=0;
      m_record.pending_time=tick.time;
      m_record.pending_deal=0;
      if(VGNormalizedPolicy(m_record.planning_policy) && !VGValidateBasketRecord(m_record))
        { Recovery("invalid normalized entry intent"); return false; }
      if(!Save()) { Recovery("cannot persist entry intent"); return false; }
      if(vg_research.Enabled()) vg_research.Event("RISK_RESERVED",m_record.identity,level,
         "reserved="+VGRNum(m_record.reserved_risk));
      if(vg_research.Enabled()) vg_research.Event("ENTRY_INTENT",m_record.identity,level,
         "request_ms="+IntegerToString(fresh.time_msc)+";quote="+VGRNum(req.price)+";volume="+VGRNum(req.volume)+
         ";stop="+VGRNum(req.sl)+";cost_quality="+EnumToString(m_cost_quality));
      MqlTick final_quote;
      if(!ExecutionQuote(fresh,final_quote) || final_quote.bid!=fresh.bid || final_quote.ask!=fresh.ask ||
         !VGTradeAllowed() || OwnOrders() || !ReservationAllows(m_record.reserved_risk) ||
         !VGStopValid(m_symbol,m_record.plan.direction,final_quote,stop) || !VGCheckRequest(req) ||
         !RecheckAddition(tick,final_quote,level,addition_permission))
        {
         // The request has not been sent. Clear only this positively unsent intent.
         m_record.pending_level=0; m_record.pending_volume=0.0; m_record.pending_price=0.0;
         m_record.pending_order=0; m_record.pending_deal=0; m_record.pending_retcode=0; m_record.pending_time=0;
         if(!Save()) Recovery("cannot persist unsent entry cancellation");
         PauseAdds(); return ResearchReject("PRE_SEND_RECHECK_FAILED",level);
        }
      const bool sent=OrderSend(req,res);
      if(vg_research.Enabled()) vg_research.Event("ENTRY_REQUEST",m_record.identity,level,
          StringFormat("sent=%d;retcode=%u;requested_price=%s;requested_lots=%s;sl=%s;response_price=%s;response_lots=%s",
                       (int)sent,res.retcode,VGRNum(req.price),VGRNum(req.volume),VGRNum(req.sl),VGRNum(res.price),VGRNum(res.volume)));
      m_record.pending_order=res.order;
      m_record.pending_retcode=res.retcode;
      m_record.pending_deal=res.deal;
      if(VGDefiniteReject(res.retcode) && res.deal==0 && res.order==0)
        {
         m_record.pending_level=0; m_record.pending_volume=0.0; m_record.pending_price=0.0;
         m_record.pending_order=0;
         m_record.pending_retcode=0;
         m_record.pending_time=0;
         m_record.pending_deal=0;
         if(m_record.member_count==0)
           {
            if(vg_research.Enabled()) vg_research.Event("RISK_RELEASED",m_record.identity,0,"reason=DEFINITE_NO_FILL;amount="+VGRNum(m_record.reserved_risk));
            ResetRecord();
           }
         Save();
         Status("ENTRY REJECTED: "+res.comment);
         return false;
        }
      // Transport failure and nonterminal outcomes are deliberately not retried.
      if(!Save()) Recovery("cannot persist execution result");
      else Status(sent ? "ENTRY RECONCILING" : "ENTRY RESULT UNKNOWN");
      m_dirty=true;
      m_add_baseline=false;
      return true;
     }

   bool SendCloseOne(const MqlTick &tick,const int index,uint &retcode)
     {
      retcode=0;
      if(index<0 || index>=m_live_count || m_record.close_ticket!=0 || !VGTradeAllowed()) return false;
      const VGExposure leg=m_live[index];
      if(!PositionSelectByTicket(leg.ticket) || !OwnPosition() ||
         (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=leg.identifier) return false;
      MqlTradeRequest req;
      MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action=TRADE_ACTION_DEAL;
      req.symbol=m_symbol;
      req.magic=m_config.magic;
      req.position=leg.ticket;
      req.volume=PositionGetDouble(POSITION_VOLUME);
      if(MathAbs(req.volume-leg.volume)>1e-9) return false;
      req.type=(m_record.plan.direction==VG_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY);
      req.price=(req.type==ORDER_TYPE_BUY ? tick.ask : tick.bid);
      req.deviation=10;
      if(m_record.exit_policy==ADAPTIVE &&
         PositionGetInteger(POSITION_TYPE)!=(m_record.plan.direction==VG_BUY ? POSITION_TYPE_BUY : POSITION_TYPE_SELL))
         return false;
      req.comment=StringFormat("VGC%I64d",tick.time_msc);
      if(!VGFilling(m_symbol,req.type_filling) || !VGCheckRequest(req))
        { m_retry=tick.time; return false; }
      m_record.close_ticket=leg.ticket;
      m_record.close_volume=leg.volume;
      m_record.close_order=0;
      m_record.close_identifier=leg.identifier;
      m_record.close_time=tick.time;
      m_record.close_tag=(long)tick.time_msc;
      m_record.close_retcode=0;
      if(m_record.planning_policy==ADAPTIVE_17 && m_close_proof.core.origin==m_record.identity)
        {
         m_close_proof.pending_response_deal=0;
         m_close_proof.core.pending_tag=m_record.close_tag; m_close_proof.core.pending_member=leg.identifier;
         m_close_proof.core.pending_cause=m_close_proof.core.trigger_ms>0 ? VG_STRUCTURAL_INTENT : VG_STRUCTURAL_OTHER;
        }
      // Even when storage is impaired, never issue a duplicate unknown close.
      // A persistence failure blocks new exposure but must not prevent
      // an emergency close of this positively owned, exact position ticket.
      if(!Save()) Status("CLOSING: persistence unavailable; volatile close intent");
      const bool sent=OrderSend(req,res);
      if(vg_research.Enabled()) vg_research.Event("CLOSE_REQUEST",m_record.identity,0,
          StringFormat("sent=%d;retcode=%u;requested_price=%s;requested_lots=%s;response_price=%s;response_lots=%s",
                       (int)sent,res.retcode,VGRNum(req.price),VGRNum(req.volume),VGRNum(res.price),VGRNum(res.volume)));
      retcode=res.retcode;
      if(m_record.exit_policy==ADAPTIVE && vg_research.Enabled())
         vg_research.Event("EXECUTION_CLOSE_REQUEST",m_record.identity,0,
           StringFormat("member=%d;request_ms=%I64d;bid=%s;ask=%s;sent=%d;retcode=%u;request_lots=%s;request_price=%s;response_lots=%s;response_price=%s;before_lots=%s",
              Known(leg.identifier)+1,tick.time_msc,VGRNum(tick.bid),VGRNum(tick.ask),(int)sent,res.retcode,
              VGRNum(req.volume),VGRNum(req.price),VGRNum(res.volume),VGRNum(res.price),VGRNum(Exposure())));
      m_record.close_order=res.order;
      m_record.close_retcode=res.retcode;
      if(m_close_proof.core.pending_tag!=0) m_close_proof.pending_response_deal=res.deal;
      if(!sent) Status("CLOSING: close request not confirmed");
      if(VGDefiniteReject(res.retcode) && res.deal==0 && res.order==0)
        {
         m_record.close_ticket=0;
         m_record.close_volume=0.0;
         m_record.close_identifier=0;
         m_record.close_time=0;
         m_record.close_tag=0;
         m_record.close_retcode=0;
         ClearCloseProofSlot();
        }
      Save();
      m_retry=tick.time;
      m_dirty=true;
      return sent;
     }

   bool ExecutionQuote(const MqlTick &previous,MqlTick &fresh)
     {
      return SymbolInfoTick(m_symbol,fresh) && VGValidQuote(fresh.bid,fresh.ask) &&
             fresh.time_msc>=previous.time_msc;
     }

   void SendClose(const MqlTick &tick)
     {
      if(!VGTradeAllowed() || m_live_count<=0 || tick.time<=m_retry || m_record.close_ticket!=0) return;
      uint code=0;
      if(m_record.exit_policy!=ADAPTIVE)
        { SendCloseOne(tick,0,code); return; }

      const long basket=m_record.identity;
      MqlTick last=tick;
      // Recovery keeps the old conservative one-request path; do not
      // accelerate a basket whose operational state is ambiguous.
      const int limit=(m_record.phase==VG_CLOSING && m_record.pending_level==0 &&
                       m_reconciled && !OwnOrders() && m_io_ok ? m_live_count : 1);
      for(int step=0;step<limit && step<VG_MAX_MEMBERS;step++)
        {
         if(m_record.identity!=basket || m_live_count<=0 || m_record.close_ticket!=0 || !VGTradeAllowed()) break;
         if(step>0 && (m_record.phase!=VG_CLOSING || !m_reconciled || !m_io_ok ||
                       m_record.pending_level!=0 || OwnOrders())) break;
         MqlTick fresh;
         if(!ExecutionQuote(last,fresh)) break;
         last=fresh;
         const int at=VGExecutionMember(m_live,m_live_count,false,m_record.plan.direction,0.0,0.0);
         if(at<0) break;
         const int member=Known(m_live[at].identifier)+1;
         const double before=Exposure();
         if(member<1) break;
         const bool sent=SendCloseOne(fresh,at,code);
         if(!sent || code!=TRADE_RETCODE_DONE) break;
         // Re-read positions and terminal deal/order evidence. The same
         // durable single close slot is reused only after reconciliation.
         MqlTick observed;
         if(!ExecutionQuote(fresh,observed)) break;
         last=observed;
         Reconcile(observed);
         const bool flat=m_record.phase==VG_FLAT;
         const bool same=m_record.identity==basket;
         const double after=(flat ? 0.0 : Exposure());
         const bool confirmed=(flat || (same && m_reconciled && m_record.phase==VG_CLOSING));
         const bool progress=VGExecutionCloseProgress(sent,code,confirmed,m_record.close_ticket!=0,before,after);
         if(vg_research.Enabled())
            vg_research.Event("EXECUTION_CLOSE_PROGRESS",basket,0,
              StringFormat("member=%d;request_ms=%I64d;retcode=%u;before_lots=%s;remaining_lots=%s;confirmed=%d;pending=%d",
                 member,fresh.time_msc,code,VGRNum(before),VGRNum(after),(int)progress,(int)(m_record.close_ticket!=0)));
         if(!progress || flat || !same) break;
        }
     }

   bool AdaptiveBoundary(const MqlTick &tick)
     {
      if(m_record.phase!=VG_ACTIVE || m_live_count<=0) return false;
      const double quote=(m_record.plan.direction==VG_BUY ? tick.bid : tick.ask);
      if(VGBoundaryReached(m_record.plan,quote))
        {
         Closing("invalidation",tick); SendClose(tick); return true;
        }
      double net;
      if(MonetaryBoundary(quote,net))
        {
         Closing("monetary loss cap",tick); SendClose(tick); return true;
        }
      if(m_record.trailing_armed && (double)m_record.plan.direction*(quote-m_record.trail_stop)<=0.0)
        {
         Closing("trailing stop",tick); SendClose(tick); return true;
        }
      return false;
     }

   bool ConfirmAdaptiveSL()
     {
      if(m_record.sl_pending_ticket==0) return true;
      for(int i=0;i<m_live_count;i++)
         if(m_live[i].ticket==m_record.sl_pending_ticket)
           {
            if(!PositionSelectByTicket(m_live[i].ticket) || !OwnPosition() ||
               (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=m_live[i].identifier ||
               MathAbs(PositionGetDouble(POSITION_VOLUME)-m_live[i].volume)>1e-9) return false;
            const double actual=PositionGetDouble(POSITION_SL);
            if(!VGExecutionStopConfirmed(m_record.plan.direction,actual,m_record.sl_pending_stop,
                  SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE)*0.1)) return false;
            m_live[i].stop=actual;
            m_record.sl_pending_ticket=0; m_record.sl_pending_stop=0.0;
            return Save();
           }
      // A missing ticket is not proof unless owned exposure/history is
      // reconciled and the ticket is positively absent.
      if(!m_reconciled || OwnOrders() || PositionSelectByTicket(m_record.sl_pending_ticket)) return false;
      m_record.sl_pending_ticket=0; m_record.sl_pending_stop=0.0;
      return Save();
     }

   void UpdateAdaptiveBrokerTrailing(const MqlTick &tick)
     {
      if(!m_record.trailing_armed || m_record.phase!=VG_ACTIVE || m_live_count<=0) return;
      MqlTick fresh;
      if(!ExecutionQuote(tick,fresh) || AdaptiveBoundary(fresh)) return;
      if(!VGTradeAllowed() || fresh.time<=m_sl_retry || !m_io_ok || !m_reconciled ||
         m_record.pending_level!=0 || m_record.close_ticket!=0 || OwnOrders()) return;
      if(!ConfirmAdaptiveSL()) return;
      const long basket=m_record.identity;
      const VG_DIRECTION direction=m_record.plan.direction;
      const double target=m_record.trail_stop;
      const int limit=m_live_count;
      for(int step=0;step<limit && step<VG_MAX_MEMBERS;step++)
        {
         MqlTick latest;
         if(!ExecutionQuote(fresh,latest)) break;
         fresh=latest;
         if(AdaptiveBoundary(fresh)) return;
         if(m_record.phase!=VG_ACTIVE || m_record.identity!=basket || !VGTradeAllowed() ||
            !m_io_ok || !m_reconciled || m_record.sl_pending_ticket!=0 || m_record.close_ticket!=0 ||
            m_record.pending_level!=0 || OwnOrders()) break;
         if(!VGStopValid(m_symbol,direction,fresh,target)) break;
         const double tolerance=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE)*0.1;
         const int at=VGExecutionMember(m_live,m_live_count,true,direction,target,tolerance);
         if(at<0) break;
         const VGExposure leg=m_live[at];
         const int member=Known(leg.identifier)+1;
         if(member<1 || !PositionSelectByTicket(leg.ticket) || !OwnPosition() ||
            (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=leg.identifier ||
            PositionGetInteger(POSITION_TYPE)!=(direction==VG_BUY ? POSITION_TYPE_BUY : POSITION_TYPE_SELL) ||
            MathAbs(PositionGetDouble(POSITION_VOLUME)-leg.volume)>1e-9)
           { Reconcile(fresh); if(m_record.phase==VG_CLOSING) SendClose(fresh); return; }
         const double old_stop=PositionGetDouble(POSITION_SL);
         if(VGExecutionStopConfirmed(direction,old_stop,target,tolerance))
           { m_live[at].stop=old_stop; continue; }
         MqlTradeRequest req;
         MqlTradeResult res;
         ZeroMemory(req); ZeroMemory(res);
         req.action=TRADE_ACTION_SLTP; req.symbol=m_symbol; req.magic=m_config.magic;
         req.position=leg.ticket; req.sl=target; req.tp=PositionGetDouble(POSITION_TP);
         m_sl_retry=fresh.time;
         if(!VGCheckRequest(req)) break;
         m_record.sl_pending_ticket=leg.ticket; m_record.sl_pending_stop=target;
         if(!Save())
           { m_record.sl_pending_ticket=0; m_record.sl_pending_stop=0.0; break; }
         const bool sent=OrderSend(req,res);
         if(vg_research.Enabled())
           {
            vg_research.Event("SL_REQUEST",basket,0,
               StringFormat("sent=%d;retcode=%u;old_sl=%s;requested_sl=%s",(int)sent,res.retcode,VGRNum(old_stop),VGRNum(target)));
            vg_research.Event("EXECUTION_SL_REQUEST",basket,0,
               StringFormat("member=%d;request_ms=%I64d;bid=%s;ask=%s;sent=%d;retcode=%u;old_sl=%s;requested_sl=%s;lots=%s",
                  member,fresh.time_msc,VGRNum(fresh.bid),VGRNum(fresh.ask),(int)sent,res.retcode,
                  VGRNum(old_stop),VGRNum(target),VGRNum(leg.volume)));
           }
         if(!sent) Status("TRAILING: broker SL modification not confirmed");
         if(VGDefiniteReject(res.retcode))
           { m_record.sl_pending_ticket=0; m_record.sl_pending_stop=0.0; Save(); break; }
         // No retcode, including NO_CHANGES, replaces actual readback.
         const bool confirmed=ConfirmAdaptiveSL();
         if(vg_research.Enabled())
            vg_research.Event("EXECUTION_SL_PROGRESS",basket,0,
               StringFormat("member=%d;request_ms=%I64d;retcode=%u;confirmed=%d;actual_sl=%s;remaining_lots=%s",
                  member,fresh.time_msc,res.retcode,(int)confirmed,
                  VGRNum(confirmed ? m_live[at].stop : EMPTY_VALUE),VGRNum(Exposure())));
         if(!VGExecutionSLProgress(sent,res.retcode,confirmed)) break;
         // A different member may have hit its server stop while the
         // synchronous modification was in flight. Reconcile before
         // touching another member; emergency closure takes precedence.
         MqlTick observed;
         if(!ExecutionQuote(fresh,observed)) break;
         fresh=observed;
         Reconcile(fresh);
         if(m_record.phase==VG_CLOSING) { SendClose(fresh); return; }
         if(m_record.identity!=basket || m_record.phase!=VG_ACTIVE || !m_reconciled) return;
        }
      MqlTick latest;
      if(ExecutionQuote(fresh,latest)) AdaptiveBoundary(latest);
     }

   void UpdateBrokerTrailing(const MqlTick &tick)
     {
      if(m_record.exit_policy==ADAPTIVE) { UpdateAdaptiveBrokerTrailing(tick); return; }
      if(!m_record.trailing_armed || !VGTradeAllowed() ||
         tick.time<=m_sl_retry || m_live_count<=0) return;
      const VG_DIRECTION direction=m_record.plan.direction;
      const double target=m_record.trail_stop;
      const double tolerance=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE)*0.1;
      if(m_record.sl_pending_ticket!=0)
        {
         bool found=false,confirmed=false;
         for(int i=0;i<m_live_count;i++)
           if(m_live[i].ticket==m_record.sl_pending_ticket)
             {
              found=true;
              const double stop=m_live[i].stop;
              confirmed=(stop!=0.0 && (direction==VG_BUY ?
                         stop+tolerance>=m_record.sl_pending_stop :
                         stop-tolerance<=m_record.sl_pending_stop));
             }
         if(found && !confirmed) return; // Unknown modification: reconcile, do not resend.
         m_record.sl_pending_ticket=0;
         m_record.sl_pending_stop=0.0;
         Save();
        }
      if(!VGStopValid(m_symbol,direction,tick,target)) return;
      for(int i=0;i<m_live_count;i++)
        {
         const VGExposure leg=m_live[i];
         if(leg.stop!=0.0 && (direction==VG_BUY ? leg.stop+tolerance>=target :
                                                  leg.stop-tolerance<=target)) continue;
         if(!PositionSelectByTicket(leg.ticket) || !OwnPosition() ||
            (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=leg.identifier) continue;
         // Re-read the actual SL; never weaken a newer server-side level.
         const double old_stop=PositionGetDouble(POSITION_SL);
         if(old_stop!=0.0 && (direction==VG_BUY ? old_stop+tolerance>=target :
                                                 old_stop-tolerance<=target)) continue;
         MqlTradeRequest req;
         MqlTradeResult res;
         ZeroMemory(req); ZeroMemory(res);
         req.action=TRADE_ACTION_SLTP;
         req.symbol=m_symbol; req.magic=m_config.magic; req.position=leg.ticket;
         req.sl=target; req.tp=PositionGetDouble(POSITION_TP);
         m_sl_retry=tick.time;
         if(!VGCheckRequest(req)) return;
         m_record.sl_pending_ticket=leg.ticket;
         m_record.sl_pending_stop=target;
         if(!Save())
           {
            // The persisted group stop already exists if the storage was
            // healthy when armed. Virtual protection and original SL remain.
            m_record.sl_pending_ticket=0;
            m_record.sl_pending_stop=0.0;
            return;
           }
         const bool sent=OrderSend(req,res);
         if(vg_research.Enabled()) vg_research.Event("SL_REQUEST",m_record.identity,0,
            StringFormat("sent=%d;retcode=%u;old_sl=%s;requested_sl=%s",(int)sent,res.retcode,VGRNum(old_stop),VGRNum(req.sl)));
         if(!sent) Status("TRAILING: broker SL modification not confirmed");
         if(VGDefiniteReject(res.retcode) || res.retcode==TRADE_RETCODE_NO_CHANGES)
           {
            m_record.sl_pending_ticket=0;
            m_record.sl_pending_stop=0.0;
           }
         Save();
         return; // bounded, one ticket modification per broker second
        }
     }

   void ManageTrailing(const MqlTick &tick,const double quote)
     {
      if(m_record.executed<=m_record.fixed_tp_max || m_record.deepest<1) return;
      const long reached=VGTrailReached(m_record.plan,m_record.deepest,quote);
      bool changed=false;
      if(reached>m_record.trail_reached)
        { m_record.trail_reached=reached; changed=true; }
      double candidate;
      const long candidate_index=m_record.trail_reached-(long)m_record.trailing_offset;
      if(candidate_index>=0 && VGTrailReference(m_record.plan,candidate_index,candidate))
        {
         const double tick_size=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE);
         if(tick_size>0.0) candidate=MathRound(candidate/tick_size)*tick_size;
         double net;
         if(VGTrailImproves(m_record.plan.direction,m_record.trailing_armed,m_record.trail_stop,candidate) &&
            Project(candidate,0.0,0.0,net) &&
            VGTrailCanArm(m_cost_known,net,VGStopValid(m_symbol,m_record.plan.direction,tick,candidate)))
           {
            m_record.trailing_armed=true;
            m_record.trail_stop=candidate;
            m_add_baseline=false;
            changed=true;
            Status("TRAILING: group protection armed");
            if(vg_research.Enabled()) vg_research.Event("TRAIL_ARM_OR_ADVANCE",m_record.identity,0,
               "stop="+VGRNum(candidate)+";net_est="+VGRNum(net)+";reached="+IntegerToString(reached));
            if(!MQLInfoInteger(MQL_OPTIMIZATION))
               PrintFormat("VWAP Grid: trailing stop=%.*f projected net=%.2f",
                           (int)SymbolInfoInteger(m_symbol,SYMBOL_DIGITS),candidate,net);
           }
        }
      if(changed && !Save())
         Status("TRAILING: persistence unavailable; additions blocked");
      if(m_record.trailing_armed) UpdateBrokerTrailing(tick);
     }

   void ExitProjection(CVGExitProjection &projection)
     {
      projection.symbol=m_symbol; projection.direction=m_record.plan.direction;
      projection.ledger=m_deal_net; projection.cost=m_cost; projection.count=m_live_count;
      for(int i=0;i<m_live_count;i++) projection.legs[i]=m_live[i];
     }

   void ExitMarket(const MqlTick &tick,const double quote,VGExitMarket &market)
     {
      market.quote=quote; market.tick_size=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE);
      const double point=SymbolInfoDouble(m_symbol,SYMBOL_POINT);
      market.stops=point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_STOPS_LEVEL);
      market.freeze=point*(double)SymbolInfoInteger(m_symbol,SYMBOL_TRADE_FREEZE_LEVEL);
      market.time_ms=tick.time_msc;
     }

   void ProtectionView(VGProtectionView &out)
     {
      CVGExitProjection p;
      ExitProjection(p);
      VGProtectionSnapshot(p,m_cost_known && m_reconciled && !m_dirty,m_record.profit_active,
         m_record.profit_peak,m_record.profit_lock_percent,
         m_record.trailing_armed ? m_record.trail_stop : 0.0,
         SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE)*0.1,out);
     }

   void ResearchShadow(const MqlTick &tick,const double quote)
     {
      if(!vg_research.Enabled() || m_record.identity<=0 || m_shadow_seen==m_record.identity ||
         m_record.phase!=VG_ACTIVE || m_live_count<=0 || m_record.deepest<1) return;
      if(m_record.trailing_armed)
        {
         m_shadow_seen=m_record.identity;
         vg_research.ShadowUnavailable(m_record.identity,"already_protected_at_observation");
         return;
        }
      CVGExitProjection p; ExitProjection(p);
      VGExitMarket m; ExitMarket(tick,quote,m);
      const bool adaptive17=m_record.planning_policy==ADAPTIVE_17;
      const bool reconciled=m_reconciled && !m_dirty && (!adaptive17 || m_net_known) &&
                            m_record.pending_level==0 && !OwnOrders();
      if(!reconciled)
        {
         // The profitable reference is unknowable on a dirty ledger. Mark
         // an observed favorable real-reference opportunity as unsupported.
         const int index=VGLevelIndex(m_record.plan,m_record.deepest)+(int)m_record.plan.direction;
         if(index>=0 && index<m_record.plan.ladder.count &&
            (double)m_record.plan.direction*(quote-m_record.plan.ladder.prices[index])>=0.0)
           {
            m_shadow_seen=m_record.identity;
            vg_research.ShadowUnavailable(m_record.identity,"unreconciled_activation_opportunity");
           }
         return;
        }
      if(adaptive17 && m_cost_quality!=VG_COST_KNOWN)
        {
         const int next=VGLevelIndex(m_record.plan,m_record.deepest)+(int)m_record.plan.direction;
         if(next>=0 && next<m_record.plan.ladder.count &&
            (double)m_record.plan.direction*(quote-m_record.plan.ladder.prices[next])>=0.0)
           {
            m_shadow_seen=m_record.identity;
            vg_research.ShadowUnavailable(m_record.identity,"unavailable_cost_at_favorable_reference");
           }
         return;
        }
      VGExitState prior; ZeroMemory(prior); prior.reached=m_record.trail_reached;
      VGExitDecision probe;
      VG_TARGET_STATUS target_status=VG_TARGET_NONE;
      if(adaptive17)
        {
         // Observational valuation must not populate or invalidate the live
         // target cache. Freeze no future fills or execution assumptions.
         double target;
         target_status=VGExitTarget17(p,m_record.plan,m_record.deepest,target);
         VGAdaptiveExit17AtTarget(p,m_record.plan,m_record.deepest,m_cost_quality,50.0,m,prior,
                                 target_status,target,probe);
        }
      else VGAdaptiveExit(p,m_record.plan,m_record.deepest,m_record.executed,m_record.fixed_tp_max,
                          m_record.trailing_offset,m_cost_known,50.0,m,prior,probe);
      if(!probe.attempt)
        {
         const int next=VGLevelIndex(m_record.plan,m_record.deepest)+(int)m_record.plan.direction;
         if((!VGValidNumber(probe.current_net) || (adaptive17 && target_status==VG_TARGET_UNAVAILABLE)) &&
            next>=0 && next<m_record.plan.ladder.count &&
            (double)m_record.plan.direction*(quote-m_record.plan.ladder.prices[next])>=0.0)
           {
            m_shadow_seen=m_record.identity;
            vg_research.ShadowUnavailable(m_record.identity,"unavailable_net_at_favorable_reference");
           }
         return;
        }
      m_shadow_seen=m_record.identity;
      if(!VGValidNumber(probe.current_net))
        { vg_research.ShadowUnavailable(m_record.identity,"projection"); return; }
      vg_research.ShadowStart(m_record.identity,m_record.plan,m_record.deepest,m_record.executed,
         m_record.fixed_tp_max,m_record.trailing_offset,m_record.pivot_tf,m_record.trail_reached,
         m_record.loss_cap,m_cost_known,p,tick,m_record.planning_policy);
     }

   void RefreshAdaptiveTarget(CVGExitProjection &projection)
     {
      if(!CostUsable() || !m_reconciled || m_dirty || !m_net_known)
        { m_target_identity=0; m_target_status=VG_TARGET_UNAVAILABLE; m_target_price=EMPTY_VALUE; return; }
      bool same=m_target_identity==m_record.identity && m_target_deepest==m_record.deepest &&
                m_target_quality==m_cost_quality && m_target_count==projection.count &&
                m_target_ledger==projection.ledger && m_target_cost==projection.cost;
      if(same) for(int i=0;i<projection.count;i++)
         if(m_target_legs[i].identifier!=projection.legs[i].identifier || m_target_legs[i].volume!=projection.legs[i].volume ||
            m_target_legs[i].price!=projection.legs[i].price || m_target_legs[i].swap!=projection.legs[i].swap)
           { same=false; break; }
      // A failed valuation is retried rather than cached forever.
      if(same && m_target_status!=VG_TARGET_UNAVAILABLE) return;
      m_target_identity=m_record.identity; m_target_deepest=m_record.deepest; m_target_quality=m_cost_quality;
      m_target_count=projection.count; m_target_ledger=projection.ledger; m_target_cost=projection.cost;
      for(int i=0;i<projection.count;i++) m_target_legs[i]=projection.legs[i];
      m_target_status=VGExitTarget17(projection,m_record.plan,m_record.deepest,m_target_price);
     }

   void ManageAdaptive(const MqlTick &tick,const double quote)
     {
      if(m_live_count<=0 || !m_reconciled || m_dirty || !m_net_known) return;
      CVGExitProjection projection;
      ExitProjection(projection);
      VGExitMarket market;
      ExitMarket(tick,quote,market);
      VGExitState prior;
      prior.active=m_record.profit_active;
      prior.reached=m_record.trail_reached;
      prior.peak=m_record.profit_peak;
      prior.stop=m_record.trail_stop;
      prior.activation_ms=m_record.activation_ms;
      prior.route=m_record.activation_route;
      VGExitDecision decision;
      if(m_record.planning_policy==ADAPTIVE_17)
        {
         RefreshAdaptiveTarget(projection);
         VGAdaptiveExit17AtTarget(projection,m_record.plan,m_record.deepest,m_cost_quality,
                          m_record.profit_lock_percent,market,prior,m_target_status,m_target_price,decision);
        }
      else VGAdaptiveExit(projection,m_record.plan,m_record.deepest,m_record.executed,
                          m_record.fixed_tp_max,m_record.trailing_offset,m_cost_known,
                          m_record.profit_lock_percent,market,prior,decision);
      if(m_record.planning_policy==ADAPTIVE_17 && vg_research.Enabled())
        {
         const string target_state=EnumToString(m_cost_quality)+"|"+EnumToString(m_target_status)+"|"+VGRNum(decision.target);
         if(target_state!=m_target_state)
           {
            m_target_state=target_state;
            vg_research.Event("ADAPTIVE17_TARGET",m_record.identity,0,
               "state="+(m_target_status==VG_TARGET_UNAVAILABLE ? "UNAVAILABLE" :
                   (m_target_status==VG_TARGET_READY ? "POSITIVE_REFERENCE" : "NO_POSITIVE_NET_TARGET"))+
               ";target="+VGRNum(decision.target)+";quality="+EnumToString(m_cost_quality)+
               ";current_net="+VGRNum(decision.current_net));
           }
        }
      // Recheck against the same real broker stop rules used by execution.
      if(decision.advanced && !VGStopValid(m_symbol,m_record.plan.direction,tick,decision.next.stop))
        {
         // Preserve valid peak and structural progress even if the final
         // broker constraint read rejects this candidate.
         if(prior.active && decision.next.peak>prior.peak)
           { m_record.profit_peak=decision.next.peak; Save(); }
         if(vg_research.Enabled())
           {
            VGProtectionView p; ProtectionView(p);
            vg_research.Protection(m_record.identity,decision,prior,p,m_cost_known,Exposure(),true);
           }
         if(m_record.trailing_armed) UpdateBrokerTrailing(tick);
         else if(m_record.planning_policy==ADAPTIVE_17 && decision.attempt &&
                 VGValidNumber(decision.current_net) && decision.current_net>0.0)
           { Closing("activation broker constraint fallback",tick); SendClose(tick); }
         return;
        }
      if(decision.fallback)
        {
         if(vg_research.Enabled())
           {
            VGProtectionView p; ProtectionView(p);
            vg_research.Protection(m_record.identity,decision,prior,p,m_cost_known,Exposure(),false);
           }
         if(vg_research.Enabled())
            vg_research.Event("FIXED_TP_HIT",m_record.identity,0,
               "target="+VGRNum(decision.target)+";net_est="+VGRNum(decision.current_net));
         Closing(m_cost_known ? "activation fallback" : "fixed TP (provisional costs)",tick);
         SendClose(tick);
         return;
        }
      if(decision.changed)
        {
         m_record.trail_reached=decision.next.reached;
         m_record.profit_peak=decision.next.peak;
         if(decision.advanced)
           {
            m_record.profit_active=decision.next.active;
            m_record.trailing_armed=decision.next.active;
            m_record.trail_stop=decision.next.stop;
            m_record.activation_ms=decision.next.activation_ms;
            m_record.activation_route=decision.next.route;
            if(m_record.planning_policy==ADAPTIVE_17) m_record.recovery_only=true;
            m_add_baseline=false;
            Status("PROTECTION ACTIVE: additions locked");
            if(vg_research.Enabled())
              {
               double net;
               if(!projection.Net(m_record.trail_stop,net)) net=EMPTY_VALUE;
               vg_research.Event("TRAIL_ARM_OR_ADVANCE",m_record.identity,0,
                  "stop="+VGRNum(m_record.trail_stop)+";net_est="+VGRNum(net)+
                  ";reached="+IntegerToString(m_record.trail_reached));
              }
           }
         // Persist each new operational high-water mark, not the periodic
         // research MFE. If this fails, retain the in-memory group protection,
         // prevent new exposure and report loss of restart durability.
         if(!Save()) Status("PROTECTION: persistence unavailable; additions blocked");
        }
      if(vg_research.Enabled())
        {
         VGProtectionView p; ProtectionView(p);
         vg_research.Protection(m_record.identity,decision,prior,p,m_cost_known,Exposure(),false);
        }
      if(m_record.trailing_armed) UpdateBrokerTrailing(tick);
     }

   // An unknown close cannot be replayed merely because a timeout elapsed.
   // Terminal order and actual volume/ledger evidence resolve it.
   void ReconcileClose(const MqlTick &tick,bool &changed)
     {
      if(m_record.close_ticket==0) return;
      const int k=Known(m_record.close_identifier);
      if(k<0 || OwnOrders()) return;
      double net,remaining;
      bool has_exit;
      if(!VGPositionLedger(m_record.close_identifier,net,remaining,has_exit) ||
         MathAbs(remaining-m_record.volumes[k])>1e-8) return;
      if(m_record.close_order==0 && m_record.close_time>0 && m_record.close_tag>0 &&
         HistorySelect(m_record.close_time,tick.time))
        {
         ulong match=0;
         bool ambiguous=false;
         const string tag=StringFormat("VGC%I64d",m_record.close_tag);
         for(int i=0;i<HistoryOrdersTotal();i++)
           {
            const ulong order=HistoryOrderGetTicket(i);
            if(order==0 || HistoryOrderGetString(order,ORDER_SYMBOL)!=m_symbol ||
               (ulong)HistoryOrderGetInteger(order,ORDER_MAGIC)!=m_config.magic ||
               (ulong)HistoryOrderGetInteger(order,ORDER_POSITION_ID)!=m_record.close_identifier ||
               HistoryOrderGetString(order,ORDER_COMMENT)!=tag) continue;
            if(m_record.planning_policy==ADAPTIVE_17)
              {
               long actual_tag,type;
               if(!VGOwnCloseOrder(order,m_record.close_identifier,m_symbol,m_config.magic,actual_tag) ||
                  actual_tag!=m_record.close_tag || !HistoryOrderGetInteger(order,ORDER_TYPE,type) ||
                  type!=(m_record.plan.direction==VG_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY))
                 { ambiguous=true; break; }
              }
            if(match!=0 && match!=order) { ambiguous=true; break; }
            match=order;
           }
         if(!ambiguous && match!=0) { m_record.close_order=match; changed=true; }
        }
      const bool order_known=m_record.close_order!=0;
      const bool terminal=order_known && TerminalOrder(m_record.close_order);
      double executed=0.0;
      if(terminal)
         executed=HistoryOrderGetDouble(m_record.close_order,ORDER_VOLUME_INITIAL)-
                  HistoryOrderGetDouble(m_record.close_order,ORDER_VOLUME_CURRENT);
      const bool resolved=VGCloseResolved(order_known,terminal,m_record.close_volume,
                                         remaining,executed,has_exit,m_record.close_retcode);
      if(!resolved) return;
      // Preserve exact request/response provenance for both kinds of close
      // before releasing the pending slot. Reconcile() commits these together.
      if(m_record.planning_policy==ADAPTIVE_17 && m_close_proof.core.pending_cause!=VG_STRUCTURAL_UNKNOWN &&
         m_close_proof.pending_response_deal!=0)
        {
         const ulong response_order=VGResponseCloseOrder(m_close_proof.pending_response_deal,m_record.close_identifier,
                  m_symbol,m_record.close_tag,m_record.plan.direction);
         if(m_record.close_order==0) m_record.close_order=response_order;
         else if(response_order!=0 && response_order!=m_record.close_order) m_close_proof.receipt_overflow=true;
        }
      if(VGFinishCloseReconciliation(m_record,m_close_proof,remaining,resolved)) changed=true;
     }

   void ClearCloseProofSlot()
     {
      m_close_proof.core.pending_tag=0; m_close_proof.core.pending_member=0;
      m_close_proof.core.pending_cause=VG_STRUCTURAL_UNKNOWN;
      m_close_proof.pending_response_deal=0;
     }

   void MemoryStatus(const string value)
     {
      if(value==m_memory_status) return;
      m_memory_status=value;
      if(vg_research.Enabled()) vg_research.Event("MEMORY_STATUS",m_record.identity,0,"state="+value+";count="+(m_io_ok ? IntegerToString(m_memory.count) : "NA"));
     }

   void ResearchCorridor(const string event,const VGStructuralCorridor &corridor,const int count,
                         const double bid=EMPTY_VALUE,const double ask=EMPTY_VALUE,const long observed_ms=0)
     {
      if(!vg_research.Enabled()) return;
      vg_research.Event(event,corridor.origin,0,
         StringFormat("origin=%I64d;direction=%d;entry=%s;invalidation=%s;rearm=%s;closed_ms=%I64d;cause=%s;count=%d;observed_ms=%I64d;bid=%s;ask=%s;source=%s",
            corridor.origin,(int)corridor.direction,VGRNum(corridor.entry),VGRNum(corridor.invalidation),VGRNum(corridor.rearm),
            corridor.closed_ms,EnumToString(corridor.cause),count,observed_ms,VGRNum(bid),VGRNum(ask),
            event=="CORRIDOR_CREATED" ? "RECONCILED_CLOSE" : (event=="CORRIDOR_RESTORED" ? "STATE_RESTORE" : "EXECUTABLE_TICK")));
     }

   void FinishClosure(const MqlTick &tick)
     {
      if(!m_io_ok) { m_record.phase=VG_RECOVERY; MemoryStatus("STORAGE_FAILED"); return; }
      if(m_closure_retry==tick.time) return;
      m_closure_retry=tick.time;
      VG_STRUCTURAL_CAUSE cause=VG_STRUCTURAL_OTHER;
      string detail="NOT_NEGATIVE_OR_LEGACY";
      if(m_close_proof.receipt_overflow) { cause=VG_STRUCTURAL_UNKNOWN; detail="RECEIPT_CAPACITY_OR_CONFLICT"; }
      else if(m_record.planning_policy==ADAPTIVE_17 && m_deal_net<0.0)
         cause=VGClassifyStructuralClosure(m_record,m_close_proof,m_symbol,m_config.magic,detail);
      if(m_record.planning_policy==ADAPTIVE_17 && detail!=m_attribution_status)
        {
         m_attribution_status=detail;
         if(vg_research.Enabled()) vg_research.Event("CLOSURE_ATTRIBUTION",m_record.identity,0,
            "cause="+EnumToString(cause)+";detail="+detail+";receipts="+IntegerToString(m_close_proof.receipt_count));
        }
      const VG_DISARM_DECISION decision=VGDisarmDecision(true,m_reconciled && m_net_known && !m_dirty,m_deal_net,cause);
      VGStructuralMemory next=m_memory;
      VGStructuralCorridor corridor; ZeroMemory(corridor);
      string failure="";
      if(m_close_proof.receipt_overflow) failure="RECEIPT_CAPACITY_OR_CONFLICT";
      else if(decision==VG_DISARM_UNRESOLVED) failure="ATTRIBUTION_UNRESOLVED";
      else if(decision==VG_DISARM_REQUIRED)
        {
         if(!VGMakeCorridor(m_record.plan,m_record.identity,tick.time_msc,cause,corridor)) failure="FROZEN_GEOMETRY_INVALID";
         else if(!VGMemoryAdd(next,corridor)) failure="CAPACITY_OR_ORIGIN_CONFLICT";
        }
      if(failure!="")
        {
         // Preserve the frozen basket and reservation, retry after evidence or rearm.
         if(m_record.phase!=VG_CLOSING) { m_record.phase=VG_CLOSING; Save(); }
         MemoryStatus(failure); Status("RECOVERY REQUIRED: "+failure+
            (failure=="ATTRIBUTION_UNRESOLVED" ? " ("+detail+")" : "")); return;
        }
      if(m_record.identity<=next.last_handoff || m_record.identity>next.last_identity)
        { m_record.phase=VG_CLOSING; MemoryStatus("ORIGIN_CONFLICT"); Status("RECOVERY REQUIRED: duplicate closure identity"); return; }
      next.last_handoff=m_record.identity;
      VGBasketRecord flat; VGInitFlatRecord(flat);
      VGCloseEvidence cleared; ZeroMemory(cleared);
      // Commit the flat transition and the memory together, before resetting the
      // frozen record, releasing admission or reporting the close a second time.
      if(!SaveSnapshot(flat,next,cleared))
        { m_record.phase=VG_RECOVERY; MemoryStatus("STORAGE_FAILED"); Status("RECOVERY REQUIRED: close handoff not committed"); return; }
      m_memory=next; m_memory_mask_valid=false;
      if(decision==VG_DISARM_REQUIRED) ResearchCorridor("CORRIDOR_CREATED",corridor,m_memory.count);
      ReportBasket();
      if(vg_research.Enabled()) vg_research.Event("RISK_RELEASED",m_record.identity,0,"reason=RECONCILED_FLAT;amount="+VGRNum(m_record.reserved_risk));
      ResetRecord(); MemoryStatus("READY");
      if(m_config.planning_policy==ADAPTIVE_17) RefreshCostModel(tick.time);
      Status("FLAT: basket closed");
     }

   void Reconcile(const MqlTick &tick)
     {
      m_live_count=0;
      m_reconciled=false;
      m_unprotected=false;
      bool changed=false,unexpected=false,unprotected=false,unmatched=false,filled=false;
      bool seen[VG_MAX_MEMBERS];
      ArrayInitialize(seen,false);
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         const ulong ticket=PositionGetTicket(i);
         if(ticket==0 || !OwnPosition()) continue;
         const ulong id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         const double volume=PositionGetDouble(POSITION_VOLUME);
         int k=Known(id);
         if(k<0 && m_record.pending_level>0 && m_record.member_count<VG_MAX_MEMBERS &&
            MatchesPending(id))
           {
            k=m_record.member_count++;
            m_record.ids[k]=id;
            m_record.volumes[k]=volume;
            m_record.levels[k]=m_record.pending_level;
            changed=true; filled=true;
           }
         if(k<0 || m_live_count>=VG_MAX_MEMBERS)
           { unmatched=true; continue; }
         seen[k]=true;
         if(volume<m_record.volumes[k]-1e-9 && m_record.phase!=VG_CLOSING) unexpected=true;
         if(volume>m_record.volumes[k]+1e-9 && m_record.pending_level!=m_record.levels[k]) unexpected=true;
         if(volume!=m_record.volumes[k])
           { m_record.volumes[k]=volume; changed=true; }
         VGExposure leg;
         leg.ticket=ticket;
         leg.identifier=id;
         leg.volume=volume;
         leg.price=PositionGetDouble(POSITION_PRICE_OPEN);
         leg.swap=PositionGetDouble(POSITION_SWAP);
         leg.profit=PositionGetDouble(POSITION_PROFIT);
         leg.stop=PositionGetDouble(POSITION_SL);
         const long expected=(m_record.plan.direction==VG_BUY ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
         if(PositionGetInteger(POSITION_TYPE)!=expected) { unmatched=true; continue; }
         const double invalid=VGInvalidation(m_record.plan);
         const double tolerance=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE)*0.1;
         if(leg.stop==0.0 || (m_record.plan.direction==VG_BUY ?
                             leg.stop<invalid-tolerance : leg.stop>invalid+tolerance))
            unprotected=true;
         m_live[m_live_count++]=leg;
         if(vg_research.Enabled() && changed) vg_research.Event("POSITION_OBSERVED",m_record.identity,m_record.levels[k],
            "member="+IntegerToString(k+1)+";lots="+VGRNum(leg.volume)+";entry="+VGRNum(leg.price)+";sl="+VGRNum(leg.stop));
        }
      for(int i=0;i<m_record.member_count;i++)
         if(!seen[i] && m_record.volumes[i]>0.0)
           {
            double net,remaining;
            bool has_exit;
            if(!VGPositionLedger(m_record.ids[i],net,remaining,has_exit) ||
               remaining>1e-8 || !has_exit)
              { m_dirty=true; continue; }
            if(m_record.phase!=VG_CLOSING) unexpected=true;
            m_record.volumes[i]=0.0; changed=true;
           }
      if(filled)
        {
         RegisterConfirmedLevel(m_record.pending_level);
         if(m_record.phase==VG_OPENING) m_record.phase=VG_ACTIVE;
         if(m_record.phase==VG_ACTIVE && !m_record.trailing_armed) Status("ACTIVE: owned fill reconciled");
         m_dirty=true;
        }
      m_unprotected=unprotected;
      if(m_record.pending_level>0 && !OwnOrders() && (changed || tick.time>m_history_retry))
        {
         m_history_retry=tick.time;
         if(DiscoverPendingOrder(tick)) changed=true;
         if(TerminalOrder(m_record.pending_order) &&
            RecoverPendingDeals(tick,unexpected,changed))
           {
            m_record.pending_level=0; m_record.pending_volume=0.0; m_record.pending_price=0.0; m_record.pending_order=0; m_record.pending_retcode=0;
            m_record.pending_deal=0; m_record.pending_time=0; changed=true;
            if(m_record.member_count==0)
              {
               if(vg_research.Enabled()) vg_research.Event("RISK_RELEASED",m_record.identity,0,"reason=TERMINAL_NO_FILL;amount="+VGRNum(m_record.reserved_risk));
               ResetRecord();
              }
           }
         else if(m_record.planning_policy!=ADAPTIVE_17 && m_record.pending_order==0 && m_record.deepest==m_record.pending_level &&
                 (m_record.pending_retcode==TRADE_RETCODE_DONE ||
                  m_record.pending_retcode==TRADE_RETCODE_DONE_PARTIAL))
           {
            m_record.pending_level=0; m_record.pending_volume=0.0; m_record.pending_price=0.0; m_record.pending_retcode=0;
            m_record.pending_deal=0; m_record.pending_time=0; changed=true;
           }
        }
      if(m_record.close_ticket!=0 && (changed || tick.time>m_history_retry))
        { m_history_retry=tick.time; ReconcileClose(tick,changed); }
      if(changed) { m_dirty=true; if(!Save()) Recovery("cannot persist reconciled fills"); }
      if(unmatched) { Recovery("unmatched symbol/magic exposure"); return; }
      if(m_dirty && (changed || tick.time>m_cost_retry))
        { m_cost_retry=tick.time; RefreshCosts(); }
      m_reconciled=m_net_known && !m_dirty;
      for(int k=0;k<m_record.member_count;k++)
         if(m_record.volumes[k]>0.0 && !seen[k]) m_reconciled=false;
      if(!m_reconciled) m_dirty=true;
      if(m_record.phase==VG_ACTIVE && !m_record.reservation_known && m_reconciled &&
         m_record.pending_level==0 && m_record.close_ticket==0 && !OwnOrders() &&
         m_record.initial_risk_known && m_record.initial_cost_known &&
         VGValidNumber(m_record.initial_risk) && m_record.initial_risk>=0.0 &&
         VGValidNumber(m_record.planned_loss) && m_record.planned_loss>=0.0)
        {
         m_record.reserved_risk=MathMax(m_record.initial_risk,m_record.planned_loss);
         m_record.reservation_known=true;
         if(!Save()) Recovery("cannot persist migrated reservation");
         else if(vg_research.Enabled()) vg_research.Event("RISK_RESERVED",m_record.identity,0,
             "source=STORED_RECONCILED_PLAN;reserved="+VGRNum(m_record.reserved_risk));
        }
      if(filled) m_remaining_stale=true;
      if(ExtendedPolicy())
        {
         if(changed || m_cost_history_dirty || m_last_cost_model==0 || tick.time<m_last_cost_model ||
            tick.time-m_last_cost_model>=(m_cost_quality==VG_COST_UNAVAILABLE ? 60 : 3600) ||
            (m_have_cost_evidence && ((m_last_cost_model<m_cost_evidence.from && tick.time>=m_cost_evidence.from) ||
               (m_last_cost_model<m_cost_evidence.until && tick.time>=m_cost_evidence.until))))
            RefreshCostModel(tick.time);
        }
      else if(filled) RefreshCostModel(tick.time);
      if(m_live_count>0 && (unprotected || unexpected) && m_record.phase!=VG_RECOVERY)
         Closing(unprotected ? "missing or weakened broker SL" : "unexpected position closure",tick);
      if(m_live_count==0 && m_record.member_count>0 && m_record.pending_level==0 &&
         m_record.close_ticket==0 && m_reconciled && !OwnOrders() &&
         m_record.phase!=VG_RECOVERY)
        {
         FinishClosure(tick);
        }
      else if(m_record.phase==VG_ACTIVE && !m_reconciled) Status("RECOVERY REQUIRED: waiting for deal history");
      else if(m_record.pending_level>0 && m_record.pending_time>0 &&
              tick.time>m_record.pending_time+5 && m_record.phase!=VG_CLOSING &&
              m_record.phase!=VG_RECOVERY)
         Status("RECOVERY REQUIRED: awaiting terminal entry evidence");
      else if(m_record.phase==VG_ACTIVE && m_record.pending_level>0)
         Status("ACTIVE: reconciling entry intent");
      else if(m_record.phase==VG_ACTIVE && !m_config_matches)
         Status("ACTIVE: input anchors changed; additions suspended");
     }

public:
   CVGBasketEngine(void)
     { m_lock=INVALID_HANDLE; m_tester=false; m_io_ok=true; m_status=""; }

   bool Init(const string symbol,const VGConfig &config)
     {
      m_symbol=symbol; m_config=config;
      m_tester=(bool)MQLInfoInteger(MQL_TESTER);
      m_io_ok=true; m_dirty=true; m_cost_known=false; m_cost=0.0; m_entry_cost=0.0;
      m_cost_history_dirty=true; m_tariff_applied=false; m_cost_entry_samples=-1; m_cost_exit_samples=-1;
      m_cost_quality=VG_COST_UNAVAILABLE; m_last_cost_model=0; m_cost_model_source="UNAVAILABLE";
      m_have_cost_evidence=VGReadTesterCostEvidence(m_cost_evidence);
      m_retry=0; m_sl_retry=0; m_history_retry=0; m_cost_retry=0; m_reconciled=false; m_config_matches=true; m_sequence=0; m_opportunity=0; m_status="";
      m_add_baseline=false; m_previous_add=0.0;
      m_operational_state=""; m_operational_reason=""; m_operational_identity=0;
      m_closed_count=0; m_winners=0; m_closed_net=0.0; m_worst_result=0.0;
      m_max_drawdown=0.0; m_max_exposure=0.0; m_metric_save=0; m_unprotected=false;
      ZeroMemory(m_memory); m_memory_generation=0; m_last_memory_ms=0; m_memory_scope=0;
      m_memory_status="READY"; m_memory_mask_valid=false;
      ResetRecord();
      m_min=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
      m_max=SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX);
      m_step=SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
      if(!VGRoundVolumeUp(config.initial_lot,m_min,m_max,m_step,m_base) ||
         (config.initial_lot>0.0 && MathAbs(m_base-config.initial_lot)>1e-9))
        { Status("Invalid Initial_Lot for broker volume grid"); return false; }
      if(!m_tester)
        {
         const string key=AccountInfoString(ACCOUNT_SERVER)+"|"+symbol;
         m_path=StringFormat("VWAPGrid_%I64d_%I64u_%I64u.bin",AccountInfoInteger(ACCOUNT_LOGIN),config.magic,Hash(key));
         m_memory_scope=Hash(m_path);
         m_lock=FileOpen(m_path+".lock",FILE_COMMON|FILE_BIN|FILE_READ|FILE_WRITE);
         if(m_lock==INVALID_HANDLE)
           {
            if(vg_research.Enabled()) vg_research.Event("OWNERSHIP",0,0,"status=BLOCKED;reason=DUPLICATE_OR_LOCK_UNAVAILABLE");
            Status("Ownership lock unavailable"); return false;
           }
         if(vg_research.Enabled()) vg_research.Event("OWNERSHIP",0,0,"status=ACQUIRED;scope=ACCOUNT_SYMBOL_MAGIC");
         if(!Load())
           {
            // Preserve an unreadable record for recovery; never replace it
            // with a guessed basket or allow new exposure.
            m_io_ok=false;
            m_record.phase=VG_RECOVERY;
            MemoryStatus("STORAGE_UNAVAILABLE");
            Status("RECOVERY REQUIRED: stored basket unreadable");
           }
        }
      if(m_record.phase!=VG_FLAT && m_record.phase!=VG_RECOVERY)
         m_config_matches=(m_record.macro_tf==config.macro_tf && m_record.pivot_tf==config.pivot_tf &&
                           m_record.micro_tf==config.micro_tf && m_record.regime_filter==config.regime_filter &&
                           m_record.requested_policy==config.planning_policy && m_record.exit_policy==config.exit_policy);
      if(m_record.phase!=VG_FLAT && m_record.planning_policy==ADAPTIVE_17)
         m_config_matches=m_config_matches && m_record.profile==(int)config.profile &&
            m_record.custom_profile==config.custom_profile && m_record.base_lot==m_base &&
            m_record.geometry_entry_cap==config.max_grid_entries && m_record.geometry_invalidation_offset==config.invalidation_offset &&
            m_record.recovery_offset==config.recovery_offset && m_record.risk_percent==config.grid_risk_percent &&
            m_record.original_cap==config.loss_cap && m_record.profit_lock_percent==config.profit_lock_percent &&
            m_record.entry_deviation==config.deviation;
      if(m_io_ok) for(int i=0;i<m_memory.count;i++) ResearchCorridor("CORRIDOR_RESTORED",m_memory.records[i],m_memory.count);
      RefreshCostModel(TimeCurrent());
      return true;
     }

   void Shutdown()
     {
      if(vg_research.Enabled() && m_record.phase!=VG_FLAT)
        {
         ResearchDeals();
         if(m_record.identity>0 && m_shadow_seen!=m_record.identity)
            vg_research.Event("SHADOW_NOT_STARTED",m_record.identity,0,"reason=run_end_before_observed_activation");
        }
      if(m_closed_count>0 && !MQLInfoInteger(MQL_OPTIMIZATION))
         PrintFormat("VG SESSION | baskets=%d positive=%d net=%.2f worst=%.2f max_account_dd=%.2f max_lots=%.8f",
                     m_closed_count,m_winners,m_closed_net,m_worst_result,m_max_drawdown,m_max_exposure);
      if(m_lock!=INVALID_HANDLE) { FileClose(m_lock); m_lock=INVALID_HANDLE; }
     }

   void TradeChanged() { m_dirty=true; m_cost_history_dirty=true; }
   string State()
     {
      string reason;
      const string state=CurrentOperationalState(TimeCurrent(),reason);
      return VGOperationalLabel(state,reason,m_status,m_memory_status);
     }
   // Sample only after the tick's decision paths, independently of rendering.
   void ResearchOperationalState(const MqlTick &tick)
     {
      if(!vg_research.Enabled() || tick.time_msc<=0) return;
      string reason;
      const string state=CurrentOperationalState(tick.time,reason);
      if(state==m_operational_state && reason==m_operational_reason && m_record.identity==m_operational_identity) return;
      m_operational_state=state; m_operational_reason=reason; m_operational_identity=m_record.identity;
      vg_research.Event("OPERATIONAL_STATE",m_record.identity,0,"state="+state+";reason="+reason);
     }
   VG_DIRECTION Direction() { return m_record.phase==VG_FLAT ? VG_NEUTRAL : m_record.plan.direction; }
   bool Flat() { return m_record.phase==VG_FLAT && m_io_ok; }
   void ResearchCostContext() { EmitCostModel(); }
   // Observe actual quote ticks independently of entry direction and regime.
   bool ObserveStructuralMemory(const MqlTick &tick)
     {
      if(!m_io_ok || tick.time_msc<=m_last_memory_ms || !VGValidQuote(tick.bid,tick.ask) || tick.bid<=0 || tick.ask<=0) return false;
      m_last_memory_ms=tick.time_msc;
      if(m_memory.count==0) return false;
      bool recovery=false;
      for(int i=0;i<m_memory.count;i++) if(VGCorridorRecovered(m_memory.records[i],tick.bid,tick.ask,tick.time_msc)) { recovery=true; break; }
      if(!recovery) return false;
      VGStructuralMemory next=m_memory;
      if(VGMemoryRearm(next,tick.bid,tick.ask,tick.time_msc)<=0) return false;
      if(!SaveSnapshot(m_record,next,m_close_proof)) return false;
      int remaining=m_memory.count;
      for(int i=0;i<m_memory.count;i++) if(VGCorridorRecovered(m_memory.records[i],tick.bid,tick.ask,tick.time_msc))
         ResearchCorridor("CORRIDOR_REARMED",m_memory.records[i],--remaining,tick.bid,tick.ask,tick.time_msc);
      m_memory=next; m_memory_mask_valid=false;
      return true;
     }
   bool StructuralMemoryReady() { return m_io_ok && m_memory.count>=0 && m_memory.count<=VG_MEMORY_CAPACITY; }
   int StructuralCount() { return StructuralMemoryReady() ? m_memory.count : -1; }
   long StructuralBlockingOrigin(const VG_DIRECTION dir,const double price)
     {
      if(!StructuralMemoryReady()) return 0;
      for(int i=0;i<m_memory.count;i++) if(VGCorridorContains(m_memory.records[i],dir,price)) return m_memory.records[i].origin;
      return 0;
     }
   int StructuralBlockedMask(const VGExtendedLadder &ladder,const VG_DIRECTION dir)
     {
      if(!StructuralMemoryReady() || ladder.count<2 || ladder.count>VG_EXTENDED_SLOTS) return (1<<VG_EXTENDED_SLOTS)-1;
      bool same=m_memory_mask_valid && m_memory_mask_count==ladder.count;
      if(same) for(int i=0;i<ladder.count;i++) if(m_memory_prices[i]!=ladder.prices[i]) { same=false; break; }
      if(!same)
        {
         m_memory_buy_mask=VGMemoryBlockedMask(m_memory,VG_BUY,ladder.prices,ladder.count);
         m_memory_sell_mask=VGMemoryBlockedMask(m_memory,VG_SELL,ladder.prices,ladder.count);
         m_memory_mask_count=ladder.count;
         for(int i=0;i<ladder.count;i++) m_memory_prices[i]=ladder.prices[i];
         m_memory_mask_valid=true;
        }
      return dir==VG_BUY ? m_memory_buy_mask : (dir==VG_SELL ? m_memory_sell_mask : 0);
     }
   bool StructuralBlocked(const VG_DIRECTION dir,const double price)
     { return VGMemoryBlocked(m_memory,dir,price); }
   bool EntryReady()
     {
      double ceiling;
      if(!Flat() || !m_reconciled || m_dirty || !m_net_known || !VGTradeAllowed() || OwnOrders()) return false;
      if(ExtendedPolicy() && !CostUsable()) { Status("ENTRY BLOCKED: invalid/unavailable cost history"); return false; }
      if(ExtendedPolicy() && !StrategyCeiling(ceiling)) { Status("ENTRY BLOCKED: strategy capacity unavailable"); return false; }
      return true;
     }

   // Protection/reconciliation runs even when market data are unavailable.
   // Return true only when the tick began and remains safely flat.
   bool Manage(const MqlTick &tick)
     {
      const bool was_flat=Flat();
      Reconcile(tick);
      ObserveAddQuote(tick);
      TrackMetrics(tick);
      if(m_record.phase==VG_RECOVERY)
        {
         double loss_net;
         // Known broker protection stays in force. If a persisted group
         // boundary is reached, close only positively identified members.
         if(m_record.plan.depth>0 && m_live_count>0 &&
            (m_unprotected || VGBoundaryReached(m_record.plan,m_record.plan.direction==VG_BUY ? tick.bid : tick.ask) ||
             MonetaryBoundary(m_record.plan.direction==VG_BUY ? tick.bid : tick.ask,loss_net) ||
             (m_record.trailing_armed && (m_record.plan.direction==VG_BUY ? tick.bid<=m_record.trail_stop : tick.ask>=m_record.trail_stop))))
           { Status("RECOVERY REQUIRED: closing known exposure at protection boundary"); SendClose(tick); }
         return false;
        }
      if(m_record.phase==VG_FLAT)
        {
         if(OwnOrders()) { Recovery("unmatched order"); return false; }
         return was_flat && Flat();
        }
      if(m_live_count>0 && VGBoundaryReached(m_record.plan,
                            m_record.plan.direction==VG_BUY ? tick.bid : tick.ask))
         Closing("invalidation",tick);
      if(m_record.phase==VG_CLOSING)
        { SendClose(tick); return false; }
      if(VGNormalizedPolicy(m_record.planning_policy))
        {
         // Only actual exposure is valued here; no scenario tree on ticks.
         m_remaining_stale=(m_remaining_ms!=tick.time_msc);
         RefreshActualRisk(tick);
        }
      const double quote=(m_record.plan.direction==VG_BUY ? tick.bid : tick.ask);
      const double entry_quote=(m_record.plan.direction==VG_BUY ? tick.ask : tick.bid);
      if(m_record.plan.depth>0)
        {
         const int reached=VGReachedDepth(m_record.plan,entry_quote);
         if(reached>m_record.reached) { m_record.reached=reached; if(!Save()) Recovery("cannot persist structural depth"); }
        }
      double net;
      if(m_live_count>0 && MonetaryBoundary(quote,net))
        { Closing("monetary loss cap",tick); SendClose(tick); return false; }
      if(m_live_count>0 && m_record.trailing_armed &&
         (m_record.plan.direction==VG_BUY ? quote<=m_record.trail_stop : quote>=m_record.trail_stop))
        { Closing("trailing stop",tick); SendClose(tick); return false; }
      if(m_record.planning_policy==ADAPTIVE_17 && m_record.deepest>0 &&
         (m_record.deepest>=m_record.plan.depth || m_record.trailing_armed) && !m_record.recovery_only)
        {
         m_record.recovery_only=true;
         if(!Save()) Recovery("cannot persist recovery-only state");
         if(vg_research.Enabled()) vg_research.Event("ADD_CONTROL",m_record.identity,0,
            "state=RECOVERY_ONLY;reason=SELECTED_ENTRIES_EXHAUSTED_OR_PROTECTED");
        }
      if(vg_research.Enabled())
         ResearchShadow(tick,quote);
      if(m_record.phase!=VG_ACTIVE || m_record.pending_level>0 || !m_reconciled || OwnOrders())
        { PauseAdds(); return false; }
      if(m_record.exit_policy==ADAPTIVE)
        { ManageAdaptive(tick,quote); return false; }
      double target;
      if(m_record.executed<=m_record.fixed_tp_max && FixedTarget(0.0,0.0,m_record.deepest,target) &&
         (m_record.plan.direction==VG_BUY ? quote>=target : quote<=target) &&
         Project(quote,0.0,0.0,net) && net>0.0)
        {
         if(vg_research.Enabled()) vg_research.Event("FIXED_TP_HIT",m_record.identity,0,
             "target="+VGRNum(target)+";net_est="+VGRNum(net));
         Closing("fixed TP",tick); SendClose(tick); return false;
        }
      ManageTrailing(tick,quote);
      return false;
     }

   void Start(const MqlTick &tick,const VGEntrySignal &signal,const VGPivotLadder &ladder,const VGVWAPSnapshot &micro,const VGRegimeDecision &regime,const VGExtendedLadder &extended)
     {
      if(vg_research.Enabled()) vg_research.Event("INITIAL_SIGNAL",0,1,
         "direction="+IntegerToString((int)signal.direction)+";pivot="+VGRNum(signal.pivot)+";quote="+VGRNum(signal.quote));
      if(!Flat() || signal.direction==VG_NEUTRAL || !VGTradeAllowed() || OwnOrders())
        { if(vg_research.Enabled()) vg_research.Event("INITIAL_REJECT",0,1,"NOT_FLAT_OR_PERMISSION"); return; }
      if(m_config.planning_policy==ADAPTIVE_17 && VGMemoryBlocked(m_memory,signal.direction,signal.pivot))
        { Status("ENTRY BLOCKED: structural memory"); return; }
      VGPlan plan;
      const bool normalized=VGNormalizedPolicy(m_config.planning_policy);
      const bool geometry=(m_config.planning_policy==RECOVERY_EFFICIENT);
      const bool adaptive17=(m_config.planning_policy==ADAPTIVE_17);
      VG_PLANNING_POLICY effective=m_config.planning_policy;
      VG_GEOMETRY_FALLBACK fallback=VG_GEOMETRY_NONE;
      bool ready=false;
      VGPlanResult geometry_selected; ZeroMemory(geometry_selected);
      double equity=0.0,budget=0.0,volume=0.0,loss=0.0,margin=0.0;
      int structural_max=0;
      const bool research=vg_research.Enabled();
      const double observed_equity=(normalized || research ? AccountInfoDouble(ACCOUNT_EQUITY) : 0.0);
      const double observed_balance=AccountInfoDouble(ACCOUNT_BALANCE);
      VGPlanningContext context;
      // Explicit initialization also covers the inactive legacy/no-research path.
      ZeroMemory(context);
      if(normalized || research) PlanningContext(tick,signal.direction,context);
      if(geometry || adaptive17)
        {
         ready=VGVolatilityReady(micro,tick.time,m_config.pivot_tf,context.tick_size);
         if(ready) context.geometry_sigma=micro.sigma;
        }
      if(research)
        {
         m_opportunity++;
         vg_research.Event("PLANNING_OPPORTUNITY",0,1,
            StringFormat("opportunity=%I64d;policy=%s;equity=%s;percent=%s;absolute_cap=%s;direction=%d;quote=%s;pivot=%s;cost_known=%d",
               m_opportunity,EnumToString(m_config.planning_policy),VGRNum(observed_equity),
               VGRNum(normalized ? m_config.grid_risk_percent : EMPTY_VALUE),VGRNum(m_config.loss_cap),
               (int)signal.direction,VGRNum(signal.quote),VGRNum(signal.pivot),(int)m_cost_known));
         if(geometry)
           {
            const double bw=(micro.valid && micro.value!=0.0 ? 2.0*micro.sigma/MathAbs(micro.value) : EMPTY_VALUE);
            vg_research.Event("GEOMETRY_CONTEXT",0,1,
               StringFormat("opportunity=%I64d;anchor=%I64d;observations=%d;sigma=%s;ready=%d;ker=%s;bandwidth=%s;expansion=%s;p80=%s;regime_known=%d;frozen=%d;rule=%s;prefer_multi=%d",
                  m_opportunity,(long)micro.anchor,micro.observations,VGRNum(micro.valid ? micro.sigma : EMPTY_VALUE),(int)ready,
                  VGRNum(regime.known ? regime.adverse_ker : EMPTY_VALUE),VGRNum(bw),
                  VGRNum(regime.known ? regime.expansion : EMPTY_VALUE),VGRNum(regime.known ? regime.p80 : EMPTY_VALUE),
                  (int)regime.known,(int)regime.frozen,EnumToString(m_config.geometry_rule),(int)m_config.prefer_multi_entry));
           }
        }
      if(adaptive17)
        {
         double ceiling;
         equity=MathMin(observed_balance,observed_equity);
         if(!ready || !extended.classified || !regime.known || regime.frozen || !context.costs_known ||
            !VGAdaptiveBudget(observed_balance,observed_equity,m_config.grid_risk_percent,m_config.loss_cap,budget) ||
            !StrategyCeiling(ceiling))
           { ResearchPlanningReject("ADAPTIVE17_READINESS_OR_COST_UNAVAILABLE"); Status("ENTRY BLOCKED: adaptive readiness/cost unavailable"); return; }
         CVGPlanningMarket market; market.symbol=m_symbol;
         VGPlanResult frontier[]; VGExtendedSearchReport search;
         if(research) vg_research.Event("ADAPTIVE17_SEARCH_START",0,0,
            "opportunity="+IntegerToString(m_opportunity)+";initial_index="+IntegerToString(signal.pivot_index)+
            ";eligible_mask="+IntegerToString(VGExtendedEligibleMask(extended,signal.direction))+
            ";budget="+VGRNum(budget)+";ceiling="+VGRNum(ceiling)+";cost_quality="+EnumToString(m_cost_quality)+
            ";scope="+(context.cost_bootstrap ? "BOOTSTRAP_SINGLETON" : "FULL"));
         const bool feasible=VGSelectExtendedPlan(market,context,extended,signal,m_config,MathMin(budget,ceiling),geometry_selected,frontier,search);
         if(research)
           {
            vg_research.Event("ADAPTIVE17_SEARCH",0,0,StringFormat("opportunity=%I64d;expected=%d;evaluated=%d;pruned=%d;unvisited=%d;feasible=%d;frontier=%d;complete=%d;reason=%s;scope=%s",
               m_opportunity,search.expected,search.evaluated,search.pruned,search.unvisited,search.feasible,search.frontier_count,(int)search.complete,search.reason,
               (context.cost_bootstrap ? "BOOTSTRAP_SINGLETON" : "FULL")));
            vg_research.Event("ADAPTIVE17_PATH_COUNTS",0,0,
               "opportunity="+IntegerToString(m_opportunity)+";expected="+IntegerToString(search.paths_expected)+
               ";visited="+IntegerToString(search.paths_visited)+";valued="+IntegerToString(search.paths_valued)+
               ";budget_rejected="+IntegerToString(search.rejected_budget)+";constraint_rejected="+IntegerToString(search.rejected_constraint)+
               ";unknown="+IntegerToString(search.rejected_unknown)+";other_rejections="+IntegerToString(search.other_rejections));
            for(int i=0;i<search.reasons;i++) vg_research.Event("ADAPTIVE17_REJECTIONS",0,0,
               "opportunity="+IntegerToString(m_opportunity)+";reason="+search.reject_reason[i]+";count="+IntegerToString(search.reject_count[i]));
            for(int i=0;i<ArraySize(frontier);i++) vg_research.Event("ADAPTIVE17_FRONTIER",0,0,
               "opportunity="+IntegerToString(m_opportunity)+";mask="+IntegerToString(VGPlanMask(frontier[i].plan))+
               ";loss="+VGRNum(frontier[i].loss)+";peak_lots="+VGRNum(frontier[i].peak_lots)+";rbr="+VGRNum(frontier[i].rbr)+
               ";nrd="+VGRNum(frontier[i].nrd)+";nsc="+VGRNum(frontier[i].nsc)+";ase="+VGRNum(frontier[i].ase));
           }
         if(!feasible) { ResearchPlanningReject(search.reason); Status("ENTRY BLOCKED: "+search.reason); return; }
         plan=geometry_selected.plan; volume=geometry_selected.next_volume; loss=geometry_selected.loss; margin=geometry_selected.margin;
         structural_max=plan.depth;
        }
      else if(normalized)
        {
         equity=observed_equity;
         if(!VGRiskBudget(equity,m_config.grid_risk_percent,m_config.loss_cap,budget))
           { if(research && !adaptive17) ResearchAlternatives(tick,signal,ladder,context,observed_equity); ResearchPlanningReject("INVALID_BUDGET"); Status("ENTRY BLOCKED: invalid normalized budget"); return; }
         CVGPlanningMarket market; market.symbol=m_symbol;
         VGPlanResult selected; ZeroMemory(selected);
         bool feasible=false;
         VGPlanResult geometries[VG_MAX_GEOMETRIES]; int count=0;
         if(geometry && ready)
           {
            count=VGEvaluateGeometries(market,context,ladder,signal,m_config,budget,geometries,structural_max);
            bool needs_fallback;
            const int chosen=VGSelectGeometry(geometries,count,m_config.geometry_rule,m_config.prefer_multi_entry,needs_fallback);
            if(chosen>=0)
              {
               selected=geometries[chosen];
               geometry_selected=selected;
               feasible=true;
              }
            else if(needs_fallback) fallback=VG_GEOMETRY_METRICS;
           }
         else if(geometry) fallback=VG_GEOMETRY_VOLATILITY;
         if(!geometry || fallback!=VG_GEOMETRY_NONE)
           {
            effective=RISK_NORMALIZED;
            VGPlanResult candidates[VG_MAX_PIVOTS];
            feasible=VGSelectRiskPlan(market,context,ladder,signal,m_config,budget,false,candidates,selected,structural_max);
            if(vg_research.Enabled())
               for(int i=0;i<VG_MAX_PIVOTS;i++)
                  if(candidates[i].status!=VG_PLAN_UNAVAILABLE) ResearchCandidate(candidates[i],budget,"ACTUAL");
           }
         if(geometry && research)
           {
            const bool normalized_evaluated=(fallback!=VG_GEOMETRY_NONE);
            ResearchGeometries(market,context,ladder,signal,budget,geometries,count,ready,
                              normalized_evaluated,normalized_evaluated && feasible,selected);
            if(fallback!=VG_GEOMETRY_NONE && !feasible)
               vg_research.Event("GEOMETRY_FALLBACK",0,0,
                  StringFormat("opportunity=%I64d;reason=%s;status=REJECTED",m_opportunity,EnumToString(fallback)));
           }
         if(!feasible)
           { if(research && !adaptive17) ResearchAlternatives(tick,signal,ladder,context,observed_equity); ResearchPlanningReject("NO_RISK_FEASIBLE_CANDIDATE"); Status("ENTRY BLOCKED: no risk-feasible candidate"); return; }
         plan=selected.plan; volume=selected.next_volume; loss=selected.loss; margin=selected.margin;
        }
      else
        {
         if(!VGBuildPlan(ladder,signal,m_config,plan))
           { if(research && !adaptive17) ResearchAlternatives(tick,signal,ladder,context,observed_equity); ResearchPlanningReject("INSUFFICIENT_REAL_PIVOTS"); Status("ENTRY BLOCKED: insufficient real pivots"); return; }
         structural_max=plan.depth;
        }
      if(vg_research.Enabled()) vg_research.Event("STRUCTURAL_PLAN",0,1,
         StringFormat("configured=%d;planned=%d;direction=%d;start_index=%d;invalidation=%s;adverse_available=%d;favorable_available=%d",
            (adaptive17 ? m_config.max_grid_entries : m_config.max_levels),plan.depth,(int)plan.direction,plan.start,VGRNum(VGInvalidation(plan)),
            plan.direction==VG_BUY ? plan.start : plan.ladder.count-1-plan.start,
            plan.direction==VG_BUY ? plan.ladder.count-1-plan.start : plan.start));
      m_record.plan=plan;
      m_record.exit_policy=m_config.exit_policy;
      m_record.profit_lock_percent=(m_config.exit_policy==ADAPTIVE ? m_config.profit_lock_percent : 50.0);
      m_record.fixed_tp_max=(adaptive17 ? 0 : m_config.fixed_tp_max);
      m_record.recovery_offset=m_config.recovery_offset;
      m_record.trailing_offset=(adaptive17 ? 1 : m_config.trailing_offset);
      m_record.loss_cap=(normalized ? budget : m_config.loss_cap);
      m_record.original_cap=m_config.loss_cap;
      m_record.planning_policy=effective;
      m_record.requested_policy=m_config.planning_policy;
      m_record.geometry_rule=m_config.geometry_rule;
      m_record.prefer_multi_entry=m_config.prefer_multi_entry;
      m_record.geometry_fallback=fallback;
      m_record.volatility_ready=ready;
      m_record.planning_sigma=((geometry || adaptive17) && micro.valid ? micro.sigma : EMPTY_VALUE);
      m_record.geometry_metrics_known=(effective==RECOVERY_EFFICIENT || adaptive17);
      m_record.geometry_entry_cap=(adaptive17 ? m_config.max_grid_entries : (geometry ? m_config.max_levels : 0));
      m_record.geometry_invalidation_offset=((geometry || adaptive17) ? m_config.invalidation_offset : 0);
      m_record.geometry_rbr=(m_record.geometry_metrics_known ? geometry_selected.rbr : EMPTY_VALUE);
      m_record.geometry_nrd=(m_record.geometry_metrics_known ? geometry_selected.nrd : EMPTY_VALUE);
      m_record.geometry_nsc=(m_record.geometry_metrics_known ? geometry_selected.nsc : EMPTY_VALUE);
      m_record.geometry_ase=(m_record.geometry_metrics_known ? geometry_selected.ase : EMPTY_VALUE);
      m_record.geometry_peak_lots=(m_record.geometry_metrics_known ? geometry_selected.peak_lots : EMPTY_VALUE);
      m_record.initiation_equity=equity;
      m_record.risk_percent=(normalized ? m_config.grid_risk_percent : 0.0);
      m_record.risk_budget=budget;
      m_record.structural_max=structural_max;
      m_record.base_lot=m_base;
      m_record.profile=(int)m_config.profile; m_record.custom_profile=m_config.custom_profile;
      if(adaptive17) { m_record.extended=extended; m_record.entry_deviation=m_config.deviation; }
      m_record.macro_tf=m_config.macro_tf; m_record.pivot_tf=m_config.pivot_tf;
      m_record.micro_tf=m_config.micro_tf; m_record.regime_filter=m_config.regime_filter;
      m_config_matches=true;
      const double quote=(plan.direction==VG_BUY ? tick.bid : tick.ask);
      if(VGBoundaryReached(plan,quote)) { if(research && !adaptive17) ResearchAlternatives(tick,signal,ladder,context,observed_equity); ResearchPlanningReject("GAP_AT_INVALIDATION"); ResetRecord(); Status("ENTRY BLOCKED: gap at invalidation"); return; }
      const bool legacy_ok=(normalized || Preflight(tick,1,signal.quote,volume,loss,margin));
      if(research && !normalized)
         vg_research.Event("PLAN_CANDIDATE",0,plan.depth,
           StringFormat("opportunity=%I64d;scope=ACTUAL_LEGACY;status=%s;risk_definition=CONTIGUOUS_PREFLIGHT;boundary=%s;loss=%s;margin=%s;cost_known=%d",
             m_opportunity,legacy_ok ? "FEASIBLE" : "REJECTED",VGRNum(VGInvalidation(plan)),
             VGRNum(legacy_ok ? loss : EMPTY_VALUE),VGRNum(legacy_ok ? margin : EMPTY_VALUE),(int)m_cost_known));
      if(!legacy_ok)
        { if(research && !adaptive17) ResearchAlternatives(tick,signal,ladder,context,observed_equity); ResearchPlanningReject("LEGACY_PREFLIGHT_REJECTED"); ResetRecord(); Status("ENTRY BLOCKED: full plan infeasible (cost/TP/recovery/margin/loss)"); return; }
      if(research && !adaptive17) ResearchAlternatives(tick,signal,ladder,context,observed_equity);
      if(!MQLInfoInteger(MQL_OPTIMIZATION))
         PrintFormat("VWAP Grid: planned depth=%d loss=%.2f margin=%.2f costs=%s",
                     plan.depth,loss,margin,m_cost_known ? "estimated" : "provisional");
      if(!ReservationAllows(loss)) { ResearchPlanningReject("STRATEGY_CAP"); ResetRecord(); Status("ENTRY BLOCKED: strategy risk ceiling"); return; }
      m_record.reserved_risk=loss; m_record.reservation_known=true; m_record.recovery_only=false;
      m_record.planned_loss=loss; m_record.planned_margin=margin;
      m_record.initial_risk=loss; m_record.initial_risk_known=true; m_record.initial_cost_known=m_cost_known;
      m_record.initial_cost_quality=m_cost_quality;
      if(normalized)
        { m_remaining_risk=loss; m_remaining_ms=tick.time_msc; m_remaining_stale=false; }
      m_sequence++;
      long identity=(long)tick.time_msc+m_sequence;
      if(identity<=m_memory.last_identity) identity=m_memory.last_identity+1;
      m_record.identity=identity; m_memory.last_identity=identity;
      m_record.phase=VG_OPENING;
      if(vg_research.Enabled())
        {
         vg_research.Event("PLAN_SELECTED",m_record.identity,1,
            StringFormat("opportunity=%I64d;policy=%s;depth=%d;structural_max=%d;initial_risk=%s;budget=%s;margin=%s;next_lots=%s;cost_known=%d",
               m_opportunity,EnumToString(m_record.planning_policy),plan.depth,structural_max,VGRNum(loss),
               VGRNum(normalized ? budget : EMPTY_VALUE),VGRNum(margin),VGRNum(volume),(int)m_cost_known));
         if(geometry || adaptive17)
           {
            if(fallback!=VG_GEOMETRY_NONE)
               vg_research.Event("GEOMETRY_FALLBACK",m_record.identity,1,
                  StringFormat("opportunity=%I64d;reason=%s;status=FEASIBLE;mask=%d",
                     m_opportunity,EnumToString(fallback),VGPlanMask(plan)));
            vg_research.Event("GEOMETRY_SELECTED",m_record.identity,1,
               StringFormat("opportunity=%I64d;requested=%s;effective=%s;rule=%s;prefer_multi=%d;reason=%s;mask=%d;entries=%d;depth=%d;budget=%s;initial_risk=%s;sigma=%s;rbr=%s;nrd=%s;nsc=%s;ase=%s;peak_lots=%s",
                  m_opportunity,EnumToString(m_record.requested_policy),EnumToString(m_record.planning_policy),
                  EnumToString(m_record.geometry_rule),(int)m_record.prefer_multi_entry,
                  (adaptive17 ? (context.cost_bootstrap ? "COST_BOOTSTRAP_SINGLETON" : "PARETO_COVERAGE_LEXICOGRAPHIC") : (fallback==VG_GEOMETRY_NONE ? "RULE_WINNER" : EnumToString(fallback))),
                  VGPlanMask(plan),VGPlannedCount(plan),plan.depth,VGRNum(budget),VGRNum(loss),VGRNum(m_record.planning_sigma),
                  VGRNum(m_record.geometry_rbr),VGRNum(m_record.geometry_nrd),VGRNum(m_record.geometry_nsc),
                  VGRNum(m_record.geometry_ase),VGRNum(m_record.geometry_peak_lots)));
           }
         string frozen="";
         for(int i=0;i<plan.ladder.count;i++) frozen+=(i==0 ? "" : "|")+VGRNum(plan.ladder.prices[i]);
         vg_research.Event("BASKET_INTENT",m_record.identity,1,
          "planned="+IntegerToString(plan.depth)+";direction="+IntegerToString((int)plan.direction)+
          ";start_index="+IntegerToString(plan.start)+";frozen="+frozen+
          ";invalidation="+VGRNum(VGInvalidation(plan))+";loss="+VGRNum(loss)+";margin="+VGRNum(margin));
        }
      const long selected_id=m_record.identity;
      if(!SendEntry(tick,1,volume))
        {
         if(vg_research.Enabled()) vg_research.Event("PLAN_EXECUTION_REJECTED",selected_id,1,
            StringFormat("opportunity=%I64d;reason=ENTRY_REQUEST_NOT_CONFIRMED",m_opportunity));
         if(m_record.phase==VG_OPENING && m_record.pending_level==0)
           { ResetRecord(); if(!Save()) Recovery("cannot persist rejected entry"); }
        }
     }

   void ResetAddQuote()
     { m_add_baseline=false; m_observed_add=false; m_crossed_add_mask=0; }

   void MarkMissed(const int mask,const string reason)
     {
      if(m_record.planning_policy!=ADAPTIVE_17 || m_record.phase!=VG_ACTIVE) return;
      const int fresh=mask&VGPlanMask(m_record.plan)&~m_record.filled_mask&~m_record.missed_mask;
      if(fresh==0) return;
      m_record.missed_mask|=fresh;
      if(!Save()) Recovery("cannot persist missed crossing");
      if(vg_research.Enabled()) vg_research.Event("ADDITION_MISSED",m_record.identity,0,
         "mask="+IntegerToString(fresh)+";reason="+reason);
     }

   void ObserveAddQuote(const MqlTick &tick)
     {
      m_crossed_add_mask=0;
      if(m_record.planning_policy!=ADAPTIVE_17 || m_record.phase!=VG_ACTIVE || m_record.deepest<1)
        { m_observed_add=false; return; }
      const double quote=m_record.plan.direction==VG_BUY ? tick.ask : tick.bid;
      if(m_observed_add)
         for(int level=m_record.deepest+1;level<=m_record.plan.depth;level++)
           if(VGLevelSelected(m_record.plan,level) && VGAdverseCross(m_record.plan.direction,m_observed_quote,quote,
                 m_record.plan.ladder.prices[VGLevelIndex(m_record.plan,level)])) m_crossed_add_mask|=1<<(level-1);
      m_observed_add=true; m_observed_quote=quote;
     }

   void PauseAdds(const string reason="GATE_CLOSED")
     {
      MarkMissed(m_crossed_add_mask,"GATE_CLOSED");
      if(m_add_baseline && vg_research.Enabled()) vg_research.Event("ADD_CONTROL",m_record.identity,0,
         "state=PAUSE_ADDS;reason="+reason);
      m_add_baseline=false; m_crossed_add_mask=0;
     }

   // Independent observational baseline, never consumed by trading logic.
   void ResearchCrossings(const MqlTick &tick,const VGVWAPSnapshot &macro,const bool allowed,const string regime_state,const bool market_ready)
     {
      if(!vg_research.Enabled()) return;
      if(m_record.phase==VG_FLAT || m_record.plan.depth<1 || m_record.deepest<1)
        { m_research_previous=false; return; }
      const double quote=m_record.plan.direction==VG_BUY ? tick.ask : tick.bid;
      if(m_research_previous && m_research_id==m_record.identity)
        {
         int level=0;
         if(m_record.planning_policy==ADAPTIVE_17)
           {
            for(int i=m_record.deepest+1;i<=m_record.plan.depth;i++)
               if(VGLevelSelected(m_record.plan,i) && VGAdverseCross(m_record.plan.direction,m_research_quote,quote,
                    m_record.plan.ladder.prices[VGLevelIndex(m_record.plan,i)])) level=i;
           }
         else level=VGSelectCrossedAddition(m_record.plan,m_record.deepest,m_research_quote,quote);
         if(level>0)
           {
            const double mid=tick.bid+(tick.ask-tick.bid)*0.5;
            const bool aligned=macro.valid && (m_record.plan.direction==VG_BUY ? mid>macro.value : mid<macro.value);
            vg_research.Event("ADDITION_CROSS",m_record.identity,level,
               StringFormat("quote=%s;pivot=%s;regime_allowed=%d;macro_aligned=%d;phase=%d;pending=%d;reconciled=%d;storage_ok=%d;config_ok=%d;trail=%d;actual_baseline=%d;macro_relation=%s;regime=%s;market_ready=%d;cost_quality=%s;recovery_only=%d",
                  VGRNum(quote),VGRNum(m_record.plan.ladder.prices[VGLevelIndex(m_record.plan,level)]),
                  (int)allowed,(int)aligned,(int)m_record.phase,m_record.pending_level,(int)m_reconciled,
                  (int)m_io_ok,(int)m_config_matches,(int)m_record.trailing_armed,(int)m_add_baseline,
                  EnumToString(VGMacroRelation(m_record.plan.direction,tick.bid,tick.ask,macro)),regime_state,
                  (int)market_ready,EnumToString(m_cost_quality),(int)m_record.recovery_only));
           }
        }
      m_research_previous=true; m_research_quote=quote; m_research_id=m_record.identity;
     }

   long ResearchId() { return m_record.identity; }
   bool ResearchFrozenChanged(const long id,const int filled,const int missed)
     { return m_record.phase!=VG_FLAT && m_record.planning_policy==ADAPTIVE_17 && m_record.plan.depth>0 &&
              (m_record.identity!=id || m_record.filled_mask!=filled || m_record.missed_mask!=missed); }

   void ObserveRegime(const bool frozen)
     {
      if(m_record.phase!=VG_ACTIVE && m_record.phase!=VG_OPENING)
        { m_was_frozen=false; return; }
      if(frozen && !m_was_frozen) m_record.freeze_count++;
      m_was_frozen=frozen;
      if(frozen && m_record.planning_policy!=ADAPTIVE_17)
         for(int i=m_record.deepest+1;i<=m_record.reached && i<=m_record.plan.depth;i++)
            if(VGLevelSelected(m_record.plan,i) && (m_record.filled_mask&(1<<(i-1)))==0) m_record.missed_mask|=1<<(i-1);
     }

   // Rendering receives a copy; no trading decision reads this view.
   void View(VGBasketView &out,const datetime now)
     {
      ZeroMemory(out);
      out.memory_ready=StructuralMemoryReady(); out.memory_status=m_memory_status;
      out.memory_buy_i=EMPTY_VALUE; out.memory_buy_r=EMPTY_VALUE;
      out.memory_sell_i=EMPTY_VALUE; out.memory_sell_r=EMPTY_VALUE;
      if(out.memory_ready) for(int i=0;i<m_memory.count;i++)
        {
         const VGStructuralCorridor c=m_memory.records[i];
         if(c.direction==VG_BUY)
           {
            out.memory_buy++;
            if(!VGValidNumber(out.memory_buy_r) || c.rearm<out.memory_buy_r)
              { out.memory_buy_i=c.invalidation; out.memory_buy_r=c.rearm; out.memory_buy_cause=EnumToString(c.cause); }
           }
         else
           {
            out.memory_sell++;
            if(!VGValidNumber(out.memory_sell_r) || c.rearm>out.memory_sell_r)
              { out.memory_sell_i=c.invalidation; out.memory_sell_r=c.rearm; out.memory_sell_cause=EnumToString(c.cause); }
           }
        }
      out.phase=m_record.phase;
      string operational_reason;
      const string operational=CurrentOperationalState(now,operational_reason);
      out.status=VGOperationalLabel(operational,operational_reason,m_status,m_memory_status);
      out.status_urgent=operational=="RECOVERY_REQUIRED" || operational=="CLOSING" ||
                        operational=="RISK_OVERRUN" || operational=="RECONCILING";
      out.cost_known=m_cost_known; out.cost_quality=m_cost_quality;
      out.reservation_known=m_record.reservation_known;
      out.reserved_risk=m_record.reservation_known ? m_record.reserved_risk : EMPTY_VALUE;
      if(!StrategyCeiling(out.strategy_ceiling)) out.strategy_ceiling=EMPTY_VALUE;
      out.recovery_only=m_record.recovery_only;
      out.add_control=m_record.recovery_only ? "RECOVERY_ONLY" : (operational=="ACTIVE" ? "ACTIVE" : "PAUSE_ADDS");
      out.extended=m_record.extended;
      out.exit_policy=(m_record.phase==VG_FLAT ? m_config.exit_policy : m_record.exit_policy);
      out.profit_lock_percent=(m_record.phase==VG_FLAT ? m_config.profit_lock_percent : m_record.profit_lock_percent);
      out.profit_active=m_record.profit_active;
      out.planning_policy=(m_record.phase==VG_FLAT ? m_config.planning_policy : m_record.planning_policy);
      out.requested_policy=(m_record.phase==VG_FLAT ? m_config.planning_policy : m_record.requested_policy);
      out.geometry_rule=(m_record.phase==VG_FLAT ? m_config.geometry_rule : m_record.geometry_rule);
      out.prefer_multi_entry=(m_record.phase==VG_FLAT ? m_config.prefer_multi_entry : m_record.prefer_multi_entry);
      out.geometry_fallback=m_record.geometry_fallback;
      out.volatility_ready=m_record.volatility_ready;
      out.planning_sigma=EMPTY_VALUE;
      out.geometry_rbr=EMPTY_VALUE; out.geometry_nrd=EMPTY_VALUE;
      out.geometry_nsc=EMPTY_VALUE; out.geometry_ase=EMPTY_VALUE; out.initial_risk=EMPTY_VALUE;
      out.initiation_equity=EMPTY_VALUE; out.risk_budget=EMPTY_VALUE;
      out.risk_percent=(VGNormalizedPolicy(out.planning_policy) ? (m_record.phase==VG_FLAT ? m_config.grid_risk_percent : m_record.risk_percent) : EMPTY_VALUE);
      out.actual_risk=EMPTY_VALUE; out.remaining_risk=EMPTY_VALUE;
      out.remaining_stale=true;
      out.protection.peak=EMPTY_VALUE; out.protection.desired=EMPTY_VALUE;
      out.protection.group_net=EMPTY_VALUE; out.protection.broker_net=EMPTY_VALUE;
      out.protection.shortfall=EMPTY_VALUE;
      out.active=m_record.phase!=VG_FLAT && m_record.plan.depth>0 &&
                 m_record.plan.ladder.count>=2;
      VGProjectBasketProfiles(m_config,m_record,out);
      out.be=EMPTY_VALUE; out.tp=EMPTY_VALUE; out.trail=EMPTY_VALUE;
      out.invalidation=EMPTY_VALUE;
      out.be_net=EMPTY_VALUE; out.tp_net=EMPTY_VALUE;
      out.trail_net=EMPTY_VALUE; out.invalidation_net=EMPTY_VALUE;
      if(!out.active) return;
      out.plan=m_record.plan;
      out.structural_max=m_record.structural_max;
      out.initial_risk=(m_record.initial_risk_known ? m_record.initial_risk : EMPTY_VALUE);
      if(out.requested_policy==RECOVERY_EFFICIENT || out.requested_policy==ADAPTIVE_17)
        {
         out.planning_sigma=m_record.planning_sigma;
         if(m_record.geometry_metrics_known)
           {
            out.geometry_rbr=m_record.geometry_rbr; out.geometry_nrd=m_record.geometry_nrd;
            out.geometry_nsc=m_record.geometry_nsc; out.geometry_ase=m_record.geometry_ase;
           }
        }
      if(VGNormalizedPolicy(out.planning_policy))
        {
         out.initiation_equity=m_record.initiation_equity;
         out.risk_budget=m_record.risk_budget;
         out.actual_risk=(m_record.phase==VG_RECOVERY || m_record.phase==VG_CLOSING ? EMPTY_VALUE : m_actual_risk);
         out.remaining_risk=m_remaining_risk;
         out.actual_risk_ms=m_risk_ms; out.remaining_risk_ms=m_remaining_ms;
         out.remaining_stale=m_remaining_stale || m_record.phase==VG_RECOVERY || m_record.phase==VG_CLOSING;
         out.risk_overrun=(VGValidNumber(out.actual_risk) && m_risk_overrun);
        }
      out.depth=m_record.reached; out.executed=m_record.executed;
      out.deepest=m_record.deepest; out.filled_mask=m_record.filled_mask;
      out.missed_mask=m_record.missed_mask;
      out.volume=Exposure();
      out.realized=m_deal_net;
      out.net_known=ObservedNet(out.floating,out.net);
      out.planned_loss=m_record.planned_loss;
      out.planned_margin=m_record.planned_margin;
      out.trailing_armed=m_record.trailing_armed;
      if(out.exit_policy==ADAPTIVE) ProtectionView(out.protection);
      out.invalidation=VGInvalidation(m_record.plan);
      out.invalidation_valid=true;
      if(!Project(out.invalidation,0.0,0.0,out.invalidation_net)) out.invalidation_net=EMPTY_VALUE;
      if(out.trailing_armed)
        { out.trail=m_record.trail_stop; out.trail_valid=true; }
      if(m_live_count<=0 || !out.net_known) return;
      out.be_valid=DisplayBE(out.be,out.be_net);
      if((m_record.executed<=m_record.fixed_tp_max || m_record.exit_policy==ADAPTIVE) && m_record.deepest>0 &&
         !m_record.profit_active)
        {
         if(m_record.planning_policy==ADAPTIVE_17)
           {
            out.tp_valid=m_reconciled && !m_dirty && CostUsable() && m_record.pending_level==0 &&
                         m_target_identity==m_record.identity && m_target_status==VG_TARGET_READY &&
                         m_target_deepest==m_record.deepest && m_target_cost==m_cost && m_target_ledger==m_deal_net;
            if(out.tp_valid) out.tp=m_target_price;
           }
         else out.tp_valid=FixedTarget(0.0,0.0,m_record.deepest,out.tp);
         if(out.tp_valid && !Project(out.tp,0.0,0.0,out.tp_net)) out.tp_net=EMPTY_VALUE;
        }
      if(m_record.exit_policy==ADAPTIVE && m_record.profit_active)
        { out.tp=EMPTY_VALUE; out.tp_net=EMPTY_VALUE; out.tp_valid=false; }
      if(out.trailing_armed)
        {
         out.trail=m_record.trail_stop;
         out.trail_valid=true;
         if(!Project(out.trail,0.0,0.0,out.trail_net)) out.trail_net=EMPTY_VALUE;
        }
     }

   // Called after Manage on the same tick, only with synchronized market data.
   // The later regime filter supplies the directional gate through allowed.
   void ConsiderAddition(const MqlTick &tick,const VGVWAPSnapshot &macro,const bool allowed,const string regime_state,const bool market_ready)
     {
      if(m_record.phase!=VG_ACTIVE || m_record.pending_level>0 || !m_reconciled || !m_io_ok || !m_config_matches || m_record.trailing_armed ||
         m_record.recovery_only || !m_record.reservation_known || !ReservationAllows(m_record.reserved_risk) ||
         m_record.deepest<1 || m_record.deepest>=m_record.plan.depth ||
         !allowed || !macro.valid || !VGTradeAllowed() || OwnOrders() ||
         (m_record.planning_policy==ADAPTIVE_17 && (m_cost_quality!=VG_COST_KNOWN || !m_net_known || m_dirty)))
        {
         string reason="GATE_CLOSED";
         if(!m_io_ok) reason="STORAGE_UNAVAILABLE";
         else if(!market_ready || !macro.valid) reason="MARKET_UNAVAILABLE";
         else if(!allowed) reason="REGIME_OR_MARKET_GATE";
         else if(m_record.recovery_only || m_record.trailing_armed) reason="RECOVERY_ONLY";
         else if(m_record.planning_policy==ADAPTIVE_17 && m_cost_quality!=VG_COST_KNOWN) reason="COST_NOT_KNOWN";
         else if(!m_reconciled || m_dirty || !m_net_known) reason="RECONCILIATION_REQUIRED";
         PauseAdds(reason); return;
        }
      const double midpoint=tick.bid+(tick.ask-tick.bid)*0.5;
      const bool aligned=(m_record.plan.direction==VG_BUY ? midpoint>macro.value : midpoint<macro.value);
      const VG_MACRO_RELATION relation=VGMacroRelation(m_record.plan.direction,tick.bid,tick.ask,macro);
      if(m_record.planning_policy==ADAPTIVE_17 ? (!VGAdaptiveAdditionPermission(relation,allowed) || !market_ready || regime_state!="NORMAL") : !aligned)
        { PauseAdds("MACRO_OR_REGIME_GATE"); return; }
      const double quote=(m_record.plan.direction==VG_BUY ? tick.ask : tick.bid);
      if(!m_add_baseline)
        {
         MarkMissed(m_crossed_add_mask,"FRESH_BASELINE_REQUIRED");
         if(m_record.phase!=VG_ACTIVE) return;
         m_add_baseline=true; m_previous_add=quote;
         if(vg_research.Enabled()) vg_research.Event("ADD_CONTROL",m_record.identity,0,"state=ACTIVE;reason=BASELINE_SEEDED");
         return;
        }
      int level=0;
      if(m_record.planning_policy==ADAPTIVE_17)
        {
         for(int i=m_record.deepest+1;i<=m_record.plan.depth;i++)
            if(VGLevelSelected(m_record.plan,i) && VGAdverseCross(m_record.plan.direction,m_previous_add,quote,m_record.plan.ladder.prices[VGLevelIndex(m_record.plan,i)])) level=i;
        }
      else level=VGSelectCrossedAddition(m_record.plan,m_record.deepest,m_previous_add,quote);
      m_previous_add=quote;
      if(level==0) return;
      const int selected_bit=1<<(level-1);
      MarkMissed(m_crossed_add_mask&~selected_bit,"DEEPER_CROSS_SELECTED");
      if(m_record.phase!=VG_ACTIVE) return;
      if(vg_research.Enabled()) vg_research.Event("ADDITION_SIGNAL",m_record.identity,level,"quote="+VGRNum(quote)+
         ";policy="+EnumToString(m_record.planning_policy)+";macro_relation="+EnumToString(relation)+
         ";regime="+regime_state+";regime_allowed="+IntegerToString((int)allowed)+";market_ready="+IntegerToString((int)market_ready));
      if(VGBoundaryReached(m_record.plan,m_record.plan.direction==VG_BUY ? tick.bid : tick.ask))
        { MarkMissed(selected_bit,"INVALIDATION_REACHED"); return; }
      double volume,loss,margin;
      if(VGNormalizedPolicy(m_record.planning_policy))
        {
         if(!RefreshActualRisk(tick))
           {
            if(vg_research.Enabled()) vg_research.Event("RISK_REVALIDATION",m_record.identity,level,
               "valid=0;reason="+(m_risk_overrun ? "EXPOSURE_RISK_OVERRUN" : "RISK_UNAVAILABLE")+
               ";actual_risk="+VGRNum(m_actual_risk)+";budget="+VGRNum(m_record.risk_budget));
            Status(m_risk_overrun ? "RISK OVERRUN: additions blocked" : "ADDITION BLOCKED: risk unavailable");
            MarkMissed(selected_bit,"RISK_UNAVAILABLE_OR_OVERRUN"); return;
           }
         VGPlanningContext context; PlanningContext(tick,m_record.plan.direction,context);
         CVGPlanningMarket market; market.symbol=m_symbol;
         VGPlanResult candidate;
         const bool valid=VGEvaluatePlan(market,context,m_record.plan,level,m_record.risk_budget,false,candidate);
         m_remaining_risk=(candidate.complete ? candidate.loss : EMPTY_VALUE);
         m_remaining_ms=tick.time_msc; m_remaining_stale=false;
         if(vg_research.Enabled()) vg_research.Event("RISK_REVALIDATION",m_record.identity,level,
            StringFormat("valid=%d;reason=%s;actual_risk=%s;remaining_risk=%s;budget=%s;expected=%d;visited=%d;cost_known=%d",
              (int)valid,candidate.reason,VGRNum(m_actual_risk),VGRNum(m_remaining_risk),
              VGRNum(m_record.risk_budget),candidate.expected,candidate.visited,(int)m_cost_known));
         if(!valid) { Status("ADDITION BLOCKED: "+candidate.reason); MarkMissed(selected_bit,candidate.reason); return; }
         volume=candidate.next_volume; loss=candidate.loss; margin=candidate.margin;
        }
      else if(!Preflight(tick,level,quote,volume,loss,margin))
        { Status("ADDITION BLOCKED: remaining plan infeasible"); return; }
      if(!MQLInfoInteger(MQL_OPTIMIZATION))
         PrintFormat("VWAP Grid: level=%d volume=%.8f planned loss=%.2f margin=%.2f costs=%s",
                     level,volume,loss,margin,m_cost_known ? "estimated" : "provisional");
      const double reserve=MathMax(m_record.reserved_risk,loss);
      if(!ReservationAllows(reserve)) { PauseAdds(); Status("PAUSE_ADDS: strategy risk ceiling"); return; }
      m_record.reserved_risk=reserve;
      m_record.planned_loss=loss; m_record.planned_margin=margin;
      if(!SendEntry(tick,level,volume,VGAdaptiveAdditionPermission(relation,allowed))) MarkMissed(selected_bit,"ENTRY_REQUEST_NOT_CONFIRMED");
     }
  };

#endif
