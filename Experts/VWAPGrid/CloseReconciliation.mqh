#ifndef VWAP_GRID_CLOSE_RECONCILIATION_MQH
#define VWAP_GRID_CLOSE_RECONCILIATION_MQH
#include "StructuralClosure.mqh"

// Broker history is the external boundary. The request resolver below is also
// used by the cumulative runner with explicit synthetic history observations.
struct VGCloseHistoryDeal
  {
   ulong member,order,magic;
   string symbol;
   long entry,type,reason,time_ms;
   double volume;
  };
struct VGCloseHistoryOrder
  {
   ulong member,magic;
   string symbol;
   long type,reason,time_ms,state;
   double initial,remaining;
   bool identity_known;
  };

class CVGCloseHistory
  {
public:
   virtual bool ReadDeal(const ulong deal,VGCloseHistoryDeal &out)
     {
      ZeroMemory(out);
      if(deal==0 || !HistoryDealSelect(deal)) return false;
      long member,order,magic;
      if(!HistoryDealGetInteger(deal,DEAL_POSITION_ID,member) ||
         !HistoryDealGetInteger(deal,DEAL_MAGIC,magic) ||
         !HistoryDealGetString(deal,DEAL_SYMBOL,out.symbol) ||
         !HistoryDealGetInteger(deal,DEAL_ENTRY,out.entry) ||
         !HistoryDealGetInteger(deal,DEAL_TYPE,out.type) ||
         !HistoryDealGetInteger(deal,DEAL_REASON,out.reason) ||
         !HistoryDealGetInteger(deal,DEAL_TIME_MSC,out.time_ms) ||
         !HistoryDealGetDouble(deal,DEAL_VOLUME,out.volume)) return false;
      out.member=(ulong)member; out.magic=(ulong)magic;
      if(HistoryDealGetInteger(deal,DEAL_ORDER,order) && order>0) out.order=(ulong)order;
      return true;
     }

   virtual bool ReadOrder(const ulong order,VGCloseHistoryOrder &out)
     {
      ZeroMemory(out);
      if(order==0 || OrderSelect(order) || !HistoryOrderSelect(order)) return false;
      if(!HistoryOrderGetInteger(order,ORDER_STATE,out.state) ||
         !HistoryOrderGetDouble(order,ORDER_VOLUME_INITIAL,out.initial) ||
         !HistoryOrderGetDouble(order,ORDER_VOLUME_CURRENT,out.remaining)) return false;
      long member=0,magic=0;
      out.identity_known=HistoryOrderGetInteger(order,ORDER_POSITION_ID,member) &&
         HistoryOrderGetInteger(order,ORDER_MAGIC,magic) &&
         HistoryOrderGetString(order,ORDER_SYMBOL,out.symbol) &&
         HistoryOrderGetInteger(order,ORDER_TYPE,out.type) &&
         HistoryOrderGetInteger(order,ORDER_REASON,out.reason) &&
         HistoryOrderGetInteger(order,ORDER_TIME_SETUP_MSC,out.time_ms);
      out.member=(ulong)member; out.magic=(ulong)magic;
      return true;
     }

   virtual ulong TaggedOrder(const VGBasketRecord &record,const string symbol,const ulong magic,const datetime now)
     {
      if(record.close_time<=0 || record.close_tag<=0 || !HistorySelect(record.close_time,now)) return 0;
      ulong match=0;
      const string tag=StringFormat("VGC%I64d",record.close_tag);
      for(int i=0;i<HistoryOrdersTotal();i++)
        {
         const ulong order=HistoryOrderGetTicket(i);
         if(order==0 || HistoryOrderGetString(order,ORDER_SYMBOL)!=symbol ||
            (ulong)HistoryOrderGetInteger(order,ORDER_MAGIC)!=magic ||
            (ulong)HistoryOrderGetInteger(order,ORDER_POSITION_ID)!=record.close_identifier ||
            HistoryOrderGetString(order,ORDER_COMMENT)!=tag) continue;
         if(record.planning_policy==ADAPTIVE_17)
           {
            long actual_tag,type;
            if(!VGOwnCloseOrder(order,record.close_identifier,symbol,magic,actual_tag) ||
               actual_tag!=record.close_tag || !HistoryOrderGetInteger(order,ORDER_TYPE,type) ||
               type!=(record.plan.direction==VG_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY)) return 0;
           }
         if(match!=0 && match!=order) return 0;
         match=order;
        }
      return match;
     }
  };

enum VG_RESPONSE_DEAL_STATUS { VG_RESPONSE_UNAVAILABLE=0, VG_RESPONSE_VERIFIED=1, VG_RESPONSE_CONFLICT=2 };

// A response ID is causal evidence; distinguish unavailable facts from a
// readable contradiction before relying on any independently returned order.
VG_RESPONSE_DEAL_STATUS VGCheckedResponseOrder(CVGCloseHistory &history,const ulong deal,const VGBasketRecord &record,
                                              const string symbol,const ulong magic,ulong &order)
  {
   order=0;
   VGCloseHistoryDeal facts;
   if(deal==0 || !history.ReadDeal(deal,facts)) return VG_RESPONSE_UNAVAILABLE;
   if(record.close_identifier==0 || record.close_tag<=0 ||
      facts.member!=record.close_identifier || facts.symbol!=symbol || facts.magic!=magic ||
      (facts.entry!=DEAL_ENTRY_OUT && facts.entry!=DEAL_ENTRY_OUT_BY) ||
      facts.reason!=DEAL_REASON_EXPERT || facts.time_ms<record.close_tag ||
      (record.plan.direction!=VG_BUY && record.plan.direction!=VG_SELL) ||
      facts.type!=(record.plan.direction==VG_BUY ? DEAL_TYPE_SELL : DEAL_TYPE_BUY) ||
      !VGValidNumber(facts.volume) || facts.volume<=0.0) return VG_RESPONSE_CONFLICT;
   order=facts.order;
   return VG_RESPONSE_VERIFIED;
  }

// Caller has already reconciled the exact owned member's live volume/ledger
// and excluded outstanding owned orders. This function never sends a request.
bool VGReconcileCloseRequest(VGBasketRecord &record,VGCloseEvidence &proof,const string symbol,
                              const ulong magic,const datetime now,const double remaining,
                              const bool has_exit,CVGCloseHistory &history)
  {
   if(record.close_ticket==0) return false;
   bool changed=false;
   const bool adaptive=record.planning_policy==ADAPTIVE_17;
   ulong candidate=record.close_order;
   bool response_candidate=false;
   VG_RESPONSE_DEAL_STATUS response_status=VG_RESPONSE_UNAVAILABLE;
   // Recover the exact causal candidate before a timeout/partial request needs
   // terminal order evidence. A missing broker comment is immaterial here.
   if(adaptive && proof.core.pending_cause!=VG_STRUCTURAL_UNKNOWN && proof.pending_response_deal!=0)
     {
      ulong response_order=0;
      response_status=VGCheckedResponseOrder(history,proof.pending_response_deal,record,symbol,magic,response_order);
      if(response_status==VG_RESPONSE_CONFLICT)
        {
         if(!proof.receipt_overflow) { proof.receipt_overflow=true; changed=true; }
         return changed;
        }
      if(response_order!=0)
        {
         if(candidate==0) { candidate=response_order; response_candidate=true; }
         else if(response_order!=candidate)
           {
            if(!proof.receipt_overflow) { proof.receipt_overflow=true; changed=true; }
            return changed;
           }
        }
     }
   // A comment can recover a request only when neither exact response ID is
   // present. It cannot replace an unavailable or contradictory response ID.
   if(candidate==0 && proof.pending_response_deal==0)
      candidate=history.TaggedOrder(record,symbol,magic,now);
   VGCloseHistoryOrder order;
   const bool read_order=candidate!=0 && history.ReadOrder(candidate,order);
   const bool owned_order=read_order && (!adaptive ||
      (order.identity_known && order.member==record.close_identifier && order.magic==magic && order.symbol==symbol &&
       order.reason==ORDER_REASON_EXPERT && order.time_ms>=record.close_tag &&
       (record.plan.direction==VG_BUY || record.plan.direction==VG_SELL) &&
       order.type==(record.plan.direction==VG_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY) &&
       VGValidNumber(order.initial) && order.initial>0.0 && VGValidNumber(order.remaining) &&
       order.remaining>=0.0 && order.remaining<=order.initial));
   if(read_order && !owned_order) return changed;
   const bool terminal=owned_order &&
      (order.state==ORDER_STATE_FILLED || order.state==ORDER_STATE_CANCELED ||
       order.state==ORDER_STATE_REJECTED || order.state==ORDER_STATE_EXPIRED);
   const double executed=terminal ? order.initial-order.remaining : 0.0;
   // An unavailable newly derived order must not remove the established DONE
   // or confirmed-flat path. Such a receipt retains only its exact deal ID.
   const bool order_known=candidate!=0 && !(response_candidate && !read_order);
   const bool resolved=VGCloseResolved(order_known,terminal,record.close_volume,
                                       remaining,executed,has_exit,record.close_retcode);
   if(!resolved) return changed;
   if(terminal)
     {
      record.close_order=candidate;
      // The proven terminal order stands on its own; an unread response deal
      // must not become a second, unverified linkage in the durable receipt.
      if(adaptive && response_status==VG_RESPONSE_UNAVAILABLE) proof.pending_response_deal=0;
     }
   return VGFinishCloseReconciliation(record,proof,remaining,resolved) || changed;
  }
#endif
