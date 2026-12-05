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
   long reason,time_ms,type;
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
bool VGReadClosureDeal(const ulong deal,const ulong member,const string symbol,bool &is_exit,VGClosureDeal &out,string &detail)
  {
   is_exit=false; ZeroMemory(out); detail="";
   long type,entry,position,order;
   if(deal==0 || !HistoryDealGetInteger(deal,DEAL_TYPE,type)) { detail="DEAL_TYPE_UNAVAILABLE"; return false; }
   if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) return true;
   out.type=type;
   if(!HistoryDealGetInteger(deal,DEAL_ENTRY,entry)) { detail="DEAL_ENTRY_UNAVAILABLE"; return false; }
   if(entry==DEAL_ENTRY_IN) return true;
   if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) { detail="DEAL_ENTRY_UNSUPPORTED"; return false; }
   string deal_symbol; double volume;
   if(!HistoryDealGetInteger(deal,DEAL_POSITION_ID,position) || (ulong)position!=member)
     { detail="DEAL_MEMBER_UNVERIFIED"; return false; }
   if(!HistoryDealGetString(deal,DEAL_SYMBOL,deal_symbol) || deal_symbol!=symbol)
     { detail="DEAL_SYMBOL_UNVERIFIED"; return false; }
   if(!HistoryDealGetDouble(deal,DEAL_VOLUME,volume) || !VGValidNumber(volume) || volume<=0.0)
     { detail="DEAL_VOLUME_UNAVAILABLE"; return false; }
   if(!HistoryDealGetInteger(deal,DEAL_REASON,out.reason)) { detail="DEAL_REASON_UNAVAILABLE"; return false; }
   if(!HistoryDealGetInteger(deal,DEAL_TIME_MSC,out.time_ms) || out.time_ms<=0)
     { detail="DEAL_TIME_UNAVAILABLE"; return false; }
   out.stop=EMPTY_VALUE;
   if(out.reason==DEAL_REASON_SL && !HistoryDealGetDouble(deal,DEAL_SL,out.stop))
     { detail="DEAL_SL_UNAVAILABLE"; return false; }
   // A direct response deal can link even when DEAL_ORDER is unavailable.
   if(HistoryDealGetInteger(deal,DEAL_ORDER,order) && order>0) out.order=(ulong)order;
   is_exit=true; return true;
  }

bool VGCloseDealSide(const VGClosureDeal &facts,const VG_DIRECTION dir)
  {
   return (dir==VG_BUY || dir==VG_SELL) && facts.type==(dir==VG_BUY ? DEAL_TYPE_SELL : DEAL_TYPE_BUY);
  }

// Derive the order of a directly returned deal only from checked exit facts.
// This also permits linking multiple partial deals of that same request.
ulong VGResponseCloseOrder(const ulong deal,const ulong member,const string symbol,
                           const long tag,const VG_DIRECTION dir)
  {
   if(deal==0 || member==0 || tag<=0 || !HistorySelectByPosition(member)) return 0;
   VGClosureDeal facts; bool is_exit; string detail;
   if(!VGReadClosureDeal(deal,member,symbol,is_exit,facts,detail) || !is_exit ||
      facts.reason!=DEAL_REASON_EXPERT || facts.time_ms<tag || !VGCloseDealSide(facts,dir)) return 0;
   return facts.order;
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

// A recovered comment-only request must identify exactly one historical order.
// Direct response receipts never depend on this optional metadata.
bool VGUniqueTaggedCloseOrder(const ulong expected,const ulong member,const string symbol,
                             const ulong magic,const long tag,const VG_DIRECTION dir)
  {
   ulong match=0;
   for(int i=0;i<HistoryOrdersTotal();i++)
     {
      const ulong order=HistoryOrderGetTicket(i);
      string comment;
      if(order==0 || !HistoryOrderGetString(order,ORDER_COMMENT,comment)) return false;
      if(comment!=StringFormat("VGC%I64d",tag)) continue;
      long actual_tag;
      if(!VGOwnCloseOrder(order,member,symbol,magic,actual_tag) || actual_tag!=tag) return false;
      long type;
      if(!HistoryOrderGetInteger(order,ORDER_TYPE,type) ||
         type!=(dir==VG_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY)) return false;
      if(match!=0 && match!=order) return false;
      match=order;
     }
   return expected!=0 && match==expected;
  }

bool VGFindLinkedClose(const string symbol,const ulong magic,const ulong member,const long tag,
                       const ulong expected_order,const long trigger_ms,const VG_DIRECTION dir,ulong &deal_out,ulong &order_out)
  {
   deal_out=0; order_out=0;
   if(member==0 || tag<trigger_ms || trigger_ms<=0 || !HistorySelectByPosition(member)) return false;
   for(int i=0;i<HistoryDealsTotal();i++)
     {
      const ulong deal=HistoryDealGetTicket(i);
      VGClosureDeal facts; bool is_exit; string detail;
      if(!VGReadClosureDeal(deal,member,symbol,is_exit,facts,detail) || !is_exit || facts.reason!=DEAL_REASON_EXPERT ||
         !VGCloseDealSide(facts,dir) || facts.time_ms<tag || (expected_order!=0 && facts.order!=expected_order)) continue;
      long actual_tag;
      if(VGOwnCloseOrder(facts.order,member,symbol,magic,actual_tag) && actual_tag==tag &&
         (expected_order!=0 || VGUniqueTaggedCloseOrder(facts.order,member,symbol,magic,tag,dir)))
        { deal_out=deal; order_out=facts.order; return true; }
     }
   return false;
  }

// A checked owned exit matches a durable request by exact response order or
// exact response deal; partial fills can share the order. The exact tagged
// history fallback is used only when the response supplied neither ID.
VG_STRUCTURAL_CAUSE VGReceiptAttribution(const VGCloseEvidence &proof,const ulong member,const ulong deal,
                                         const VGClosureDeal &facts,const VG_DIRECTION dir,const long history_tag=0)
  {
   if(member==0 || deal==0 || facts.reason!=DEAL_REASON_EXPERT || !VGCloseDealSide(facts,dir) ||
      proof.receipt_count<0 || proof.receipt_count>VG_CLOSE_RECEIPT_CAPACITY || proof.receipt_overflow) return VG_STRUCTURAL_UNKNOWN;
   int matched=0; VG_STRUCTURAL_CAUSE cause=VG_STRUCTURAL_UNKNOWN;
   // IDs take precedence over a historical tag. Conflicting direct IDs
   // cannot be rescued by a plausible-looking comment from another request.
   for(int i=0;i<proof.receipt_count;i++)
     {
      const VGCloseReceipt r=proof.receipts[i];
      const bool by_deal=r.response_deal!=0 && r.response_deal==deal;
      const bool by_order=r.order!=0 && r.order==facts.order;
      if(!by_deal && !by_order) continue;
      if(r.member!=member || r.tag<=0 || facts.time_ms<r.tag ||
         (by_deal && r.order!=0 && facts.order!=0 && !by_order)) return VG_STRUCTURAL_UNKNOWN;
      matched++; cause=r.cause;
     }
   if(matched==1) return (cause==VG_STRUCTURAL_INTENT || cause==VG_STRUCTURAL_OTHER) ? cause : VG_STRUCTURAL_UNKNOWN;
   if(matched!=0 || history_tag<=0) return VG_STRUCTURAL_UNKNOWN;
   for(int i=0;i<proof.receipt_count;i++)
     {
      const VGCloseReceipt r=proof.receipts[i];
      if(r.member==member && r.order==0 && r.response_deal==0 && r.tag==history_tag && facts.time_ms>=r.tag)
        { matched++; cause=r.cause; }
     }
   return matched==1 && (cause==VG_STRUCTURAL_INTENT || cause==VG_STRUCTURAL_OTHER) ? cause : VG_STRUCTURAL_UNKNOWN;
  }

// Positive structural attribution wins over mixed nonstructural exits. Otherwise
// every material exit must be classifiable; do not infer from adverse fill price.
VG_STRUCTURAL_CAUSE VGClassifyStructuralClosure(const VGBasketRecord &record,const VGCloseEvidence &proof,
                                                const string symbol,const ulong magic,string &detail)
  {
   detail="NO_EXIT_EVIDENCE";
   if(!VGValidateCloseEvidence(record,proof)) { detail="INVALID_CLOSE_EVIDENCE"; return VG_STRUCTURAL_UNKNOWN; }
   if(proof.receipt_overflow) { detail="RECEIPT_CAPACITY_OR_CONFLICT"; return VG_STRUCTURAL_UNKNOWN; }
   bool seen=false,unknown=false;
   ulong linked_deal=0,linked_order=0;
   // Validated schema-9 historical receipts retain their original strict link.
   if(proof.core.linked_deal!=0 && HistorySelectByPosition(proof.core.linked_member))
     {
      VGClosureDeal facts; bool is_exit; long tag; string read_detail;
      if(VGReadClosureDeal(proof.core.linked_deal,proof.core.linked_member,symbol,is_exit,facts,read_detail) && is_exit &&
         facts.reason==DEAL_REASON_EXPERT && VGCloseDealSide(facts,record.plan.direction) &&
         facts.order==proof.core.linked_order && facts.time_ms>=proof.core.linked_tag &&
         VGOwnCloseOrder(facts.order,proof.core.linked_member,symbol,magic,tag) && tag==proof.core.linked_tag)
        { detail="LEGACY_LINKED_HARD_CLOSE"; return VG_STRUCTURAL_INTENT; }
     }
   if(proof.core.uncertain_tag>0 && VGFindLinkedClose(symbol,magic,proof.core.uncertain_member,proof.core.uncertain_tag,
           proof.core.uncertain_order,proof.core.trigger_ms,record.plan.direction,linked_deal,linked_order))
     { detail="LEGACY_RECOVERED_HARD_CLOSE"; return VG_STRUCTURAL_INTENT; }
   for(int k=0;k<record.member_count;k++)
     {
      const ulong member=record.ids[k];
      if(!HistorySelectByPosition(member)) { unknown=true; detail="POSITION_HISTORY_UNAVAILABLE"; continue; }
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         const ulong deal=HistoryDealGetTicket(i);
         VGClosureDeal facts; bool is_exit; string read_detail;
         if(!VGReadClosureDeal(deal,member,symbol,is_exit,facts,read_detail)) { unknown=true; detail=read_detail; continue; }
         if(!is_exit) continue;
         if(!VGCloseDealSide(facts,record.plan.direction)) { unknown=true; detail="DEAL_SIDE_UNVERIFIED"; continue; }
         seen=true;
         if(facts.reason==DEAL_REASON_SL)
           {
            const VG_STRUCTURAL_CAUSE cause=VGStopAttribution(facts,VGInvalidation(record.plan),record.extended.tick_size,true);
            if(cause==VG_STRUCTURAL_SL) { detail="VERIFIED_HARD_SL"; return cause; }
            if(cause==VG_STRUCTURAL_UNKNOWN) { unknown=true; detail="STOP_EVIDENCE_UNAVAILABLE"; }
           }
         else if(facts.reason==DEAL_REASON_EXPERT)
           {
            VG_STRUCTURAL_CAUSE cause=VGReceiptAttribution(proof,member,deal,facts,record.plan.direction);
            if(cause==VG_STRUCTURAL_UNKNOWN)
              {
               long tag;
               if(VGOwnCloseOrder(facts.order,member,symbol,magic,tag) &&
                  VGUniqueTaggedCloseOrder(facts.order,member,symbol,magic,tag,record.plan.direction))
                  cause=VGReceiptAttribution(proof,member,deal,facts,record.plan.direction,tag);
              }
            if(cause==VG_STRUCTURAL_INTENT) { detail="VERIFIED_HARD_CLOSE_RECEIPT"; return cause; }
            if(cause==VG_STRUCTURAL_UNKNOWN) { unknown=true; detail=(proof.legacy_unlinked ? "LEGACY_EXPERT_LINK_UNAVAILABLE" : "EXPERT_CLOSE_LINK_UNAVAILABLE"); }
           }
         else if(facts.reason!=DEAL_REASON_CLIENT && facts.reason!=DEAL_REASON_MOBILE && facts.reason!=DEAL_REASON_WEB &&
                 facts.reason!=DEAL_REASON_TP && facts.reason!=DEAL_REASON_SO && facts.reason!=DEAL_REASON_ROLLOVER &&
                 facts.reason!=DEAL_REASON_VMARGIN && facts.reason!=DEAL_REASON_SPLIT && facts.reason!=DEAL_REASON_CORPORATE_ACTION)
           { unknown=true; detail="EXIT_REASON_UNCLASSIFIED"; }
        }
     }
   if(seen && !unknown) { detail="VERIFIED_NONSTRUCTURAL"; return VG_STRUCTURAL_OTHER; }
   return VG_STRUCTURAL_UNKNOWN;
  }
#endif
