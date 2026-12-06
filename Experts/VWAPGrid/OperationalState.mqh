#ifndef VWAP_GRID_OPERATIONAL_STATE_MQH
#define VWAP_GRID_OPERATIONAL_STATE_MQH
#include "BasketState.mqh"

// Read-only projection. Neither the result nor its diagnostic cache is an
// admission, execution, persistence or protection input.
struct VGOperationalFacts
  {
   VG_BASKET_PHASE phase;
   bool storage_ok,memory_ok,ledger_ready,pending_entry,pending_overdue;
   bool unprotected,risk_known,risk_overrun,trailing,recovery_only,config_matches,add_ready;
  };

string VGOperationalState(const VGOperationalFacts &f,string &reason)
  {
   if(!f.storage_ok) { reason="STORAGE"; return "RECOVERY_REQUIRED"; }
   if(!f.memory_ok) { reason="MEMORY"; return "RECOVERY_REQUIRED"; }
   if(f.phase==VG_RECOVERY) { reason="RECOVERY_PHASE"; return "RECOVERY_REQUIRED"; }
   if(f.phase==VG_CLOSING) { reason="CLOSE_IN_PROGRESS"; return "CLOSING"; }
   if(f.phase==VG_FLAT) { reason="NO_BASKET"; return "FLAT"; }
   if(f.unprotected) { reason="BROKER_PROTECTION"; return "RECOVERY_REQUIRED"; }
   if(f.pending_entry && f.pending_overdue) { reason="ENTRY_EVIDENCE"; return "RECOVERY_REQUIRED"; }
   if(f.pending_entry || f.phase==VG_OPENING) { reason="ENTRY_INTENT"; return "RECONCILING"; }
   if(!f.ledger_ready) { reason="DEAL_HISTORY"; return "RECONCILING"; }
   if(f.risk_known && f.risk_overrun) { reason="BUDGET_EXCEEDED"; return "RISK_OVERRUN"; }
   if(f.trailing) { reason="COMMITTED_STOP"; return "PROTECTION_ACTIVE"; }
   if(f.recovery_only) { reason="FROZEN_PLAN"; return "RECOVERY_ONLY"; }
   if(!f.risk_known) { reason="RISK_UNAVAILABLE"; return "PAUSE_ADDS"; }
   if(!f.config_matches) { reason="CONFIG_MISMATCH"; return "PAUSE_ADDS"; }
   if(!f.add_ready) { reason="ADD_GATE"; return "PAUSE_ADDS"; }
   reason="ADDS_READY"; return "ACTIVE";
  }

string VGOperationalLabel(const string state,const string reason,const string historical,const string memory_status)
  {
   if(state=="FLAT")
     {
      if(StringFind(historical,"ENTRY BLOCKED:")==0 || StringFind(historical,"ENTRY REJECTED:")==0 ||
         StringFind(historical,"FLAT:")==0) return historical;
      return "FLAT";
     }
   if(state=="RECOVERY_REQUIRED")
     {
      if(reason=="MEMORY") return "RECOVERY REQUIRED: "+memory_status;
      if(reason=="RECOVERY_PHASE" && StringFind(historical,"RECOVERY REQUIRED:")==0 &&
         historical!="RECOVERY REQUIRED: waiting for deal history" &&
         historical!="RECOVERY REQUIRED: awaiting terminal entry evidence") return historical;
      if(reason=="STORAGE") return "RECOVERY REQUIRED: storage";
      if(reason=="ENTRY_EVIDENCE") return "RECOVERY REQUIRED: entry evidence";
      if(reason=="BROKER_PROTECTION") return "RECOVERY REQUIRED: broker SL";
      return "RECOVERY REQUIRED";
     }
   if(state=="CLOSING") return StringFind(historical,"CLOSING:")==0 ? historical : "CLOSING";
   if(state=="RECONCILING") return reason=="DEAL_HISTORY" ? "RECONCILING: deal history" : "RECONCILING: entry intent";
   if(state=="RISK_OVERRUN") return "RISK OVERRUN: additions blocked";
   if(state=="PROTECTION_ACTIVE") return "PROTECTION ACTIVE";
   if(state=="PAUSE_ADDS" && reason=="CONFIG_MISMATCH") return "PAUSE_ADDS: input anchors changed";
   if(state=="PAUSE_ADDS" && reason=="RISK_UNAVAILABLE") return "PAUSE_ADDS: risk unavailable";
   return state;
  }

#endif
