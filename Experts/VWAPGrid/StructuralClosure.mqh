#ifndef VWAP_GRID_STRUCTURAL_CLOSURE_MQH
#define VWAP_GRID_STRUCTURAL_CLOSURE_MQH
#include "DurableMemory.mqh"

enum VG_DISARM_DECISION { VG_DISARM_UNRESOLVED=0, VG_DISARM_SKIP=1, VG_DISARM_REQUIRED=2 };
VG_DISARM_DECISION VGDisarmDecision(const bool flat,const bool ledger_known,const double net,const VG_STRUCTURAL_CAUSE cause)
  {
   if(!flat || !ledger_known || !VGValidNumber(net)) return VG_DISARM_UNRESOLVED;
   if(net>=0.0 || cause==VG_STRUCTURAL_OTHER) return VG_DISARM_SKIP;
   return cause==VG_STRUCTURAL_SL || cause==VG_STRUCTURAL_INTENT ? VG_DISARM_REQUIRED : VG_DISARM_UNRESOLVED;
  }
struct VGClosureDeal
  {
   ulong order;
   long reason,time_ms;
   double stop;
  };

// DEAL_REASON_SL and DEAL_SL on a checked owned exit deal establish the
// activated stop at closure. Do not require a second historical order lookup.
VG_STRUCTURAL_CAUSE VGStopAttribution(const VGClosureDeal &facts,const double hard,const double tick,
                                      const bool verified_owned_exit)
  {
   const double sl=facts.stop;
   if(!verified_owned_exit || facts.reason!=DEAL_REASON_SL ||
      !VGValidNumber(sl) || !VGValidNumber(hard) || !VGValidNumber(tick) ||
      sl<=0.0 || hard<=0.0 || tick<=0.0 || sl/tick>9e15 || hard/tick>9e15) return VG_STRUCTURAL_UNKNOWN;
   return MathRound(sl/tick)==MathRound(hard/tick) ? VG_STRUCTURAL_SL : VG_STRUCTURAL_OTHER;
  }

// Read checked exit facts only. Non-price account records are not exit evidence.
bool VGReadClosureDeal(const ulong deal,const ulong member,const string symbol,bool &is_exit,VGClosureDeal &out)
  {
   is_exit=false; ZeroMemory(out);
   long type,entry,position,order;
   if(deal==0 || !HistoryDealGetInteger(deal,DEAL_TYPE,type)) return false;
   if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) return true;
   if(!HistoryDealGetInteger(deal,DEAL_ENTRY,entry)) return false;
   if(entry==DEAL_ENTRY_IN) return true;
   if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) return false;
   string deal_symbol; double volume;
   if(!HistoryDealGetInteger(deal,DEAL_POSITION_ID,position) || (ulong)position!=member ||
      !HistoryDealGetString(deal,DEAL_SYMBOL,deal_symbol) || deal_symbol!=symbol ||
      !HistoryDealGetDouble(deal,DEAL_VOLUME,volume) || !VGValidNumber(volume) || volume<=0.0 ||
      !HistoryDealGetInteger(deal,DEAL_REASON,out.reason) ||
      !HistoryDealGetInteger(deal,DEAL_TIME_MSC,out.time_ms) || out.time_ms<=0) return false;
   out.stop=EMPTY_VALUE;
   if(out.reason==DEAL_REASON_SL)
     {
      if(!HistoryDealGetDouble(deal,DEAL_SL,out.stop)) return false;
      // A server SL deal is authoritative even if order metadata is unavailable.
      if(HistoryDealGetInteger(deal,DEAL_ORDER,order) && order>0) out.order=(ulong)order;
     }
   else
     {
      // Preserve the strict order linkage for EA-close attribution and other exits.
      if(!HistoryDealGetInteger(deal,DEAL_ORDER,order) || order<=0) return false;
      out.order=(ulong)order;
     }
   is_exit=true; return true;
  }

bool VGClosureOrder(const ulong order,const ulong member,const string symbol,const long expected_reason)
  {
   long position,reason; string order_symbol;
   return order>0 && HistoryOrderGetInteger(order,ORDER_POSITION_ID,position) && (ulong)position==member &&
          HistoryOrderGetString(order,ORDER_SYMBOL,order_symbol) && order_symbol==symbol &&
          HistoryOrderGetInteger(order,ORDER_REASON,reason) && reason==expected_reason;
  }

bool VGOwnCloseOrder(const ulong order,const ulong member,const string symbol,const ulong magic,long &tag)
  {
   tag=0; long order_magic; string comment;
   if(!VGClosureOrder(order,member,symbol,ORDER_REASON_EXPERT) ||
      !HistoryOrderGetInteger(order,ORDER_MAGIC,order_magic) || (ulong)order_magic!=magic ||
      !HistoryOrderGetString(order,ORDER_COMMENT,comment) || StringFind(comment,"VGC")!=0) return false;
   tag=StringToInteger(StringSubstr(comment,3));
   return tag>0 && comment==StringFormat("VGC%I64d",tag);
  }

bool VGFindLinkedClose(const string symbol,const ulong magic,const ulong member,const long tag,
                       const ulong expected_order,const long trigger_ms,ulong &deal_out,ulong &order_out)
  {
   deal_out=0; order_out=0;
   if(member==0 || tag<trigger_ms || trigger_ms<=0 || !HistorySelectByPosition(member)) return false;
   for(int i=0;i<HistoryDealsTotal();i++)
     {
      const ulong deal=HistoryDealGetTicket(i);
      VGClosureDeal facts; bool is_exit;
      if(!VGReadClosureDeal(deal,member,symbol,is_exit,facts) || !is_exit || facts.reason!=DEAL_REASON_EXPERT ||
         facts.time_ms<trigger_ms || (expected_order!=0 && facts.order!=expected_order)) continue;
      long actual_tag;
      if(VGOwnCloseOrder(facts.order,member,symbol,magic,actual_tag) && actual_tag==tag)
        { deal_out=deal; order_out=facts.order; return true; }
     }
   return false;
  }

// Positive structural attribution wins over mixed nonstructural exits. Otherwise
// every material exit must be classifiable; do not infer from adverse fill price.
VG_STRUCTURAL_CAUSE VGClassifyStructuralClosure(const VGBasketRecord &record,const VGCloseEvidence &proof,
                                                const string symbol,const ulong magic)
  {
   bool seen=false,unknown=false;
   ulong linked_deal=0,linked_order=0;
   if(proof.linked_deal!=0 && HistorySelectByPosition(proof.linked_member))
     {
      VGClosureDeal facts; bool is_exit; long tag;
      if(VGReadClosureDeal(proof.linked_deal,proof.linked_member,symbol,is_exit,facts) && is_exit &&
         facts.reason==DEAL_REASON_EXPERT && facts.order==proof.linked_order && facts.time_ms>=proof.trigger_ms &&
         VGOwnCloseOrder(facts.order,proof.linked_member,symbol,magic,tag) && tag==proof.linked_tag)
         return VG_STRUCTURAL_INTENT;
     }
   if(proof.uncertain_tag>0 && VGFindLinkedClose(symbol,magic,proof.uncertain_member,proof.uncertain_tag,
           proof.uncertain_order,proof.trigger_ms,linked_deal,linked_order)) return VG_STRUCTURAL_INTENT;
   for(int k=0;k<record.member_count;k++)
     {
      const ulong member=record.ids[k];
      if(!HistorySelectByPosition(member)) { unknown=true; continue; }
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         VGClosureDeal facts; bool is_exit;
         if(!VGReadClosureDeal(HistoryDealGetTicket(i),member,symbol,is_exit,facts)) { unknown=true; continue; }
         if(!is_exit) continue;
         seen=true;
         if(facts.reason==DEAL_REASON_SL)
           {
            const VG_STRUCTURAL_CAUSE cause=VGStopAttribution(facts,VGInvalidation(record.plan),record.extended.tick_size,true);
            if(cause==VG_STRUCTURAL_SL) return cause;
            if(cause==VG_STRUCTURAL_UNKNOWN) unknown=true;
           }
         else if(facts.reason==DEAL_REASON_EXPERT)
           {
            long tag;
            if(proof.other_ms<=0 || !VGOwnCloseOrder(facts.order,member,symbol,magic,tag) || tag<proof.other_ms ||
               (proof.trigger_ms>0 && tag>=proof.trigger_ms)) unknown=true;
           }
         else if(facts.reason!=DEAL_REASON_CLIENT && facts.reason!=DEAL_REASON_MOBILE && facts.reason!=DEAL_REASON_WEB &&
                 facts.reason!=DEAL_REASON_TP && facts.reason!=DEAL_REASON_SO && facts.reason!=DEAL_REASON_ROLLOVER &&
                 facts.reason!=DEAL_REASON_VMARGIN && facts.reason!=DEAL_REASON_SPLIT && facts.reason!=DEAL_REASON_CORPORATE_ACTION)
            unknown=true;
        }
     }
   return seen && !unknown ? VG_STRUCTURAL_OTHER : VG_STRUCTURAL_UNKNOWN;
  }
#endif
