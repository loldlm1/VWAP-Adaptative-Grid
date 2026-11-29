#ifndef VWAP_GRID_BASKET_ENGINE_MQH
#define VWAP_GRID_BASKET_ENGINE_MQH
#include "BasketMath.mqh"

enum VG_BASKET_PHASE { VG_FLAT=0, VG_OPENING=1, VG_ACTIVE=2, VG_CLOSING=3, VG_RECOVERY=4 };
struct VGBasketRecord
  {
   int schema;
   VG_BASKET_PHASE phase;
   long identity;
   VGPlan plan;
   int executed;
   int deepest;
   int reached;
   int member_count;
   ulong ids[VG_MAX_MEMBERS];
   double volumes[VG_MAX_MEMBERS];
   int pending_level;
   ulong pending_order;
   uint pending_retcode;
   ulong close_ticket;
   ulong close_order;
   double close_volume;
   bool trailing_armed;
   long trail_reached;
   double trail_stop;
   ulong sl_pending_ticket;
   double sl_pending_stop;
  };

class CVGBasketEngine
  {
private:
   VGConfig m_config;
   string m_symbol,m_path,m_status;
   int m_lock;
   bool m_tester,m_dirty,m_cost_known,m_net_known,m_io_ok;
   double m_cost,m_deal_net,m_base,m_min,m_max,m_step;
   VGBasketRecord m_record;
   VGExposure m_live[VG_MAX_MEMBERS];
   int m_live_count;
   datetime m_retry,m_sl_retry;
   long m_sequence;
   bool m_add_baseline;
   double m_previous_add;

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
         if(!MQLInfoInteger(MQL_OPTIMIZATION)) Print("VWAP Grid: ",status);
        }
     }

   void ResetRecord()
     {
      ZeroMemory(m_record);
      m_record.schema=3;
      m_record.trail_reached=-1;
      m_record.phase=VG_FLAT;
      m_live_count=0;
      m_deal_net=0.0;
      m_net_known=true;
      m_add_baseline=false;
     }

   bool Save()
     {
      if(m_tester) return true;
      const string tmp=m_path+".tmp";
      const int handle=FileOpen(tmp,FILE_BIN|FILE_WRITE|FILE_COMMON);
      if(handle==INVALID_HANDLE) { m_io_ok=false; return false; }
      const uint bytes=FileWriteStruct(handle,m_record);
      FileFlush(handle);
      FileClose(handle);
      if(bytes!=sizeof(m_record) || !FileMove(tmp,FILE_COMMON,m_path,FILE_COMMON|FILE_REWRITE))
        { m_io_ok=false; return false; }
      return true;
     }

   bool Load()
     {
      if(m_tester || !FileIsExist(m_path,FILE_COMMON)) return true;
      const int handle=FileOpen(m_path,FILE_BIN|FILE_READ|FILE_COMMON);
      if(handle==INVALID_HANDLE) return false;
      VGBasketRecord stored;
      ZeroMemory(stored);
      const bool size_ok=(FileSize(handle)==sizeof(stored));
      const uint bytes=(size_ok ? FileReadStruct(handle,stored) : 0);
      FileClose(handle);
      if(bytes!=sizeof(stored) || stored.schema!=3 || stored.phase<VG_FLAT ||
         stored.phase>VG_RECOVERY || stored.member_count<0 || stored.member_count>VG_MAX_MEMBERS)
         return false;
      if(stored.phase!=VG_FLAT &&
         (stored.plan.ladder.count<2 || stored.plan.ladder.count>VG_MAX_PIVOTS ||
          stored.plan.depth<1 || stored.plan.depth>VG_MAX_PIVOTS ||
          stored.plan.invalidation_index<0 || stored.plan.invalidation_index>=stored.plan.ladder.count ||
          stored.plan.start<0 || stored.plan.start>=stored.plan.ladder.count ||
          stored.executed<0 || stored.deepest<0 || stored.deepest>stored.plan.depth ||
          stored.reached<0 || stored.reached>stored.plan.depth ||
          stored.pending_level<0 || stored.pending_level>stored.plan.depth ||
          stored.trail_reached< -1 || (stored.trailing_armed &&
          (!VGValidNumber(stored.trail_stop) || stored.trail_stop==0.0)) ||
          (stored.plan.direction!=VG_BUY && stored.plan.direction!=VG_SELL)))
         return false;
      m_record=stored;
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

   void Closing(const string reason)
     {
      if(m_record.phase!=VG_CLOSING)
        {
         m_record.phase=VG_CLOSING;
         Save();
        }
      m_add_baseline=false;
      Status("CLOSING: "+reason);
     }

   void RefreshCosts()
     {
      m_net_known=true;
      m_deal_net=0.0;
      for(int i=0;i<m_record.member_count;i++)
        {
         double net=0.0;
         if(!VGPositionDealNet(m_record.ids[i],net)) m_net_known=false;
         else m_deal_net+=net;
        }
      m_dirty=!m_net_known;
     }

   bool Project(const double exit_price,const double extra_volume,const double extra_price,double &net)
     {
      net=m_deal_net;
      if(!m_net_known) return false;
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
         net+=gross-extra_volume*2.0*m_cost;
        }
      return VGValidNumber(net);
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
   bool SimNet(const double exit_price,const double &volumes[],const double &entries[],
               const int count,double &net)
     {
      if(!Project(exit_price,0.0,0.0,net)) return false;
      for(int i=0;i<count;i++)
        {
         double gross;
         if(!VGProjectedProfit(m_symbol,m_record.plan.direction,volumes[i],entries[i],exit_price,gross))
            return false;
         net+=gross-2.0*m_cost*volumes[i];
        }
      return VGValidNumber(net);
     }

   bool SimProfitableTarget(const int level,const double &volumes[],const double &entries[],
                            const int count)
     {
      const int dir=(int)m_record.plan.direction;
      const int entry=VGLevelIndex(m_record.plan,level);
      if(entry<0) return false;
      for(int i=entry+dir;i>=0 && i<m_record.plan.ladder.count;i+=dir)
        {
         double net;
         if(!SimNet(m_record.plan.ladder.prices[i],volumes,entries,count,net)) return false;
         if(net>0.0) return true;
        }
      return false;
     }

   double DirectionalAccountVolume()
     {
      const long side=(m_record.plan.direction==VG_BUY ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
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
         if(m_record.plan.direction==VG_BUY ? buy : sell) total+=OrderGetDouble(ORDER_VOLUME_CURRENT);
        }
      return total;
     }

   bool Preflight(const MqlTick &tick,const int first_level,const double actual_quote,double &candidate_volume,
                  double &planned_loss,double &planned_margin)
     {
      candidate_volume=0.0;
      planned_loss=0.0;
      planned_margin=0.0;
      if(!m_net_known || first_level<1 || first_level>m_record.plan.depth ||
         !VGValidNumber(actual_quote)) return false;
      double volumes[VG_MAX_PIVOTS],entries[VG_MAX_PIVOTS];
      int count=0;
      double total_volume=DirectionalAccountVolume();
      const double volume_limit=SymbolInfoDouble(m_symbol,SYMBOL_VOLUME_LIMIT);
      const double free_margin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      const double invalidation=VGInvalidation(m_record.plan);
      const double current_exit=(m_record.plan.direction==VG_BUY ? tick.bid : tick.ask);
      const double spread=tick.ask-tick.bid;
      double current_net;
      if(!Project(current_exit,0.0,0.0,current_net) ||
         !VGValidNumber(free_margin) || free_margin<0.0 || spread<0.0) return false;
      for(int level=first_level;level<=m_record.plan.depth;level++)
        {
         const double entry=(level==first_level ? actual_quote :
                            m_record.plan.ladder.prices[VGLevelIndex(m_record.plan,level)]);
         MqlTick projected_tick=tick;
         if(m_record.plan.direction==VG_BUY)
           { projected_tick.ask=entry; projected_tick.bid=entry-spread; }
         else
           { projected_tick.bid=entry; projected_tick.ask=entry+spread; }
         if(!VGStopValid(m_symbol,m_record.plan.direction,projected_tick,invalidation)) return false;
         double volume=m_base;
         if(level>1)
           {
            const int recovery=VGRecoveryIndex(m_record.plan,level,m_config.recovery_offset);
            if(recovery<0) return false;
            const double target=m_record.plan.ladder.prices[recovery];
            double existing,profit;
            if(!SimNet(target,volumes,entries,count,existing) ||
               !VGProjectedProfit(m_symbol,m_record.plan.direction,m_base,entry,target,profit))
               return false;
            const double gain=profit/m_base-2.0*m_cost;
            if(!VGRecoveryVolume(existing,gain,m_base,m_min,m_max,m_step,volume)) return false;
            double verified;
            if(!VGProjectedProfit(m_symbol,m_record.plan.direction,volume,entry,target,verified) ||
               existing+verified-2.0*m_cost*volume<-1e-8) return false;
           }
         if(level==first_level) candidate_volume=volume;
         volumes[count]=volume; entries[count]=entry; count++;
         total_volume+=volume;
         if(volume_limit>0.0 && total_volume>volume_limit+1e-9) return false;
         double margin=0.0;
         if(!OrderCalcMargin(VGOrderType(m_record.plan.direction),m_symbol,volume,entry,margin) ||
            !VGValidNumber(margin) || margin<0.0) return false;
         planned_margin+=margin;
         if(planned_margin>free_margin || !VGValidNumber(planned_margin)) return false;
         double net;
         if(!SimNet(invalidation,volumes,entries,count,net) || !VGWithinLossCap(net,m_config.loss_cap))
            return false;
         // Existing equity already includes live exposure; account for its
         // projected incremental deterioration plus new margin, without
         // assuming hedge credits or a guaranteed stop fill.
         if(planned_margin+MathMax(0.0,current_net-net)>free_margin) return false;
         planned_loss=MathMax(planned_loss,MathMax(0.0,-net));
         if(m_record.executed+count<=m_config.fixed_tp_max &&
            !SimProfitableTarget(level,volumes,entries,count)) return false;
        }
      return candidate_volume>0.0;
     }

   bool TerminalOrder(const ulong ticket)
     {
      if(ticket==0 || OrderSelect(ticket) || !HistoryOrderSelect(ticket)) return false;
      const long state=HistoryOrderGetInteger(ticket,ORDER_STATE);
      return state==ORDER_STATE_FILLED || state==ORDER_STATE_CANCELED ||
             state==ORDER_STATE_REJECTED || state==ORDER_STATE_EXPIRED;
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

   bool SendEntry(const MqlTick &tick,const int level,const double volume)
     {
      if(!m_io_ok || !VGTradeAllowed() || OwnOrders() || m_record.pending_level>0) return false;
      const double stop=VGInvalidation(m_record.plan);
      if(!VGStopValid(m_symbol,m_record.plan.direction,tick,stop))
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
      if(!VGFilling(m_symbol,req.type_filling) || !VGCheckRequest(req)) return false;
      m_record.pending_level=level;
      m_record.pending_order=0;
      m_record.pending_retcode=0;
      if(!Save()) { Recovery("cannot persist entry intent"); return false; }
      const bool sent=OrderSend(req,res);
      m_record.pending_order=res.order;
      m_record.pending_retcode=res.retcode;
      if(VGDefiniteReject(res.retcode) && res.deal==0 && res.order==0)
        {
         m_record.pending_level=0;
         m_record.pending_order=0;
         m_record.pending_retcode=0;
         if(m_record.member_count==0) ResetRecord();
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

   void SendClose(const MqlTick &tick)
     {
      if(!VGTradeAllowed() || m_live_count<=0 || tick.time<=m_retry) return;
      if(m_record.close_ticket!=0)
        {
         if(m_record.close_order!=0 && OrderSelect(m_record.close_order)) return;
         int idx=-1;
         for(int i=0;i<m_live_count;i++) if(m_live[i].ticket==m_record.close_ticket) idx=i;
         if(idx>=0 && m_live[idx].volume>=m_record.close_volume-1e-9)
           {
            if(m_record.close_order==0 || OrderSelect(m_record.close_order)) return;
            if(!HistoryOrderSelect(m_record.close_order)) return;
            const long state=HistoryOrderGetInteger(m_record.close_order,ORDER_STATE);
            if(state!=ORDER_STATE_REJECTED && state!=ORDER_STATE_CANCELED && state!=ORDER_STATE_EXPIRED)
               return;
           }
         m_record.close_ticket=0;
         m_record.close_order=0;
         m_record.close_volume=0.0;
         if(!Save()) return;
        }
      const VGExposure leg=m_live[0];
      MqlTradeRequest req;
      MqlTradeResult res;
      ZeroMemory(req); ZeroMemory(res);
      req.action=TRADE_ACTION_DEAL;
      req.symbol=m_symbol;
      req.magic=m_config.magic;
      req.position=leg.ticket;
      req.volume=leg.volume;
      req.type=(m_record.plan.direction==VG_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY);
      req.price=(req.type==ORDER_TYPE_BUY ? tick.ask : tick.bid);
      req.deviation=10;
      if(!VGFilling(m_symbol,req.type_filling) || !VGCheckRequest(req))
        { m_retry=tick.time; return; }
      m_record.close_ticket=leg.ticket;
      m_record.close_volume=leg.volume;
      m_record.close_order=0;
      // Even when storage is impaired, never issue a duplicate unknown close.
      // A persistence failure blocks new exposure but must not prevent
      // an emergency close of this positively owned, exact position ticket.
      if(!Save()) Status("CLOSING: persistence unavailable; volatile close intent");
      OrderSend(req,res);
      m_record.close_order=res.order;
      if(VGDefiniteReject(res.retcode) && res.deal==0 && res.order==0)
        {
         m_record.close_ticket=0;
         m_record.close_volume=0.0;
        }
      Save();
      m_retry=tick.time;
      m_dirty=true;
     }

   void UpdateBrokerTrailing(const MqlTick &tick)
     {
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
         OrderSend(req,res);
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
      if(m_record.executed<=m_config.fixed_tp_max || m_record.deepest<1) return;
      const long reached=VGTrailReached(m_record.plan,m_record.deepest,quote);
      bool changed=false;
      if(reached>m_record.trail_reached)
        { m_record.trail_reached=reached; changed=true; }
      double candidate;
      const long candidate_index=m_record.trail_reached-(long)m_config.trailing_offset;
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
            if(!MQLInfoInteger(MQL_OPTIMIZATION))
               PrintFormat("VWAP Grid: trailing stop=%.*f projected net=%.2f",
                           (int)SymbolInfoInteger(m_symbol,SYMBOL_DIGITS),candidate,net);
           }
        }
      if(changed && !Save())
         Status("TRAILING: persistence unavailable; additions blocked");
      if(m_record.trailing_armed) UpdateBrokerTrailing(tick);
     }

   void Reconcile(const MqlTick &tick)
     {
      m_live_count=0;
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
            changed=true; filled=true;
           }
         if(k<0 || m_live_count>=VG_MAX_MEMBERS)
           { unmatched=true; continue; }
         seen[k]=true;
         if(volume<m_record.volumes[k]-1e-9 && m_record.phase!=VG_CLOSING) unexpected=true;
         if(volume!=m_record.volumes[k])
           { m_record.volumes[k]=volume; changed=true; }
         VGExposure leg;
         leg.ticket=ticket;
         leg.identifier=id;
         leg.volume=volume;
         leg.price=PositionGetDouble(POSITION_PRICE_OPEN);
         leg.swap=PositionGetDouble(POSITION_SWAP);
         leg.stop=PositionGetDouble(POSITION_SL);
         const long expected=(m_record.plan.direction==VG_BUY ? POSITION_TYPE_BUY : POSITION_TYPE_SELL);
         if(PositionGetInteger(POSITION_TYPE)!=expected) { unmatched=true; continue; }
         const double invalid=VGInvalidation(m_record.plan);
         const double tolerance=SymbolInfoDouble(m_symbol,SYMBOL_TRADE_TICK_SIZE)*0.1;
         if(leg.stop==0.0 || (m_record.plan.direction==VG_BUY ?
                             leg.stop<invalid-tolerance : leg.stop>invalid+tolerance))
            unprotected=true;
         m_live[m_live_count++]=leg;
        }
      for(int i=0;i<m_record.member_count;i++)
         if(!seen[i] && m_record.volumes[i]>0.0)
           {
            if(m_record.phase!=VG_CLOSING) unexpected=true;
            m_record.volumes[i]=0.0; changed=true;
           }
      if(filled)
        {
         if(m_record.pending_level>m_record.deepest)
           {
            m_record.executed++;
            m_record.deepest=m_record.pending_level;
            m_record.reached=(int)MathMax(m_record.reached,m_record.deepest);
            if(!m_record.trailing_armed) m_record.trail_reached=-1;
           }
         if(m_record.phase==VG_OPENING) m_record.phase=VG_ACTIVE;
         if(m_record.phase==VG_ACTIVE && !m_record.trailing_armed) Status("ACTIVE: owned fill reconciled");
         m_dirty=true;
        }
      if(m_record.pending_level>0 && !OwnOrders())
        {
         const bool observed_fill=(m_record.deepest==m_record.pending_level);
         const bool terminal=TerminalOrder(m_record.pending_order) ||
                             (m_record.pending_order==0 && observed_fill &&
                              (m_record.pending_retcode==TRADE_RETCODE_DONE ||
                               m_record.pending_retcode==TRADE_RETCODE_DONE_PARTIAL));
         if(terminal && observed_fill)
           {
            m_record.pending_level=0; m_record.pending_order=0; m_record.pending_retcode=0;
            changed=true;
           }
         else if(terminal && !observed_fill &&
                 m_record.pending_order!=0 &&
                 HistoryOrderGetInteger(m_record.pending_order,ORDER_STATE)!=ORDER_STATE_FILLED &&
                 HistoryOrderGetDouble(m_record.pending_order,ORDER_VOLUME_CURRENT)>=
                 HistoryOrderGetDouble(m_record.pending_order,ORDER_VOLUME_INITIAL)-1e-9)
           {
            m_record.pending_level=0; m_record.pending_order=0; m_record.pending_retcode=0;
            if(m_record.member_count==0) ResetRecord();
            changed=true;
           }
        }
      if(changed) { m_dirty=true; if(!Save()) Recovery("cannot persist reconciled fills"); }
      if(unmatched) { Recovery("unmatched symbol/magic exposure"); return; }
      if(m_dirty) RefreshCosts();
      if(filled)
        {
         double estimate;
         if(VGEstimateCost(m_symbol,tick.time,estimate)) { m_cost=estimate; m_cost_known=true; }
        }
      if(m_live_count>0 && (unprotected || unexpected) && m_record.phase!=VG_RECOVERY)
         Closing(unprotected ? "missing or weakened broker SL" : "unexpected position closure");
      if(m_live_count==0 && m_record.member_count>0 && m_record.pending_level==0 && !OwnOrders() &&
         m_record.phase!=VG_RECOVERY)
        {
         if(m_net_known && !MQLInfoInteger(MQL_OPTIMIZATION))
            PrintFormat("VWAP Grid: basket net result %.2f",m_deal_net);
         ResetRecord();
         if(!Save()) Recovery("cannot persist flat state");
        }
     }

public:
   CVGBasketEngine(void)
     { m_lock=INVALID_HANDLE; m_tester=false; m_io_ok=true; m_status=""; }

   bool Init(const string symbol,const VGConfig &config)
     {
      m_symbol=symbol; m_config=config;
      m_tester=(bool)MQLInfoInteger(MQL_TESTER);
      m_io_ok=true; m_dirty=true; m_cost_known=false; m_cost=0.0;
      m_retry=0; m_sl_retry=0; m_sequence=0; m_status="";
      m_add_baseline=false; m_previous_add=0.0;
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
         m_lock=FileOpen(m_path+".lock",FILE_COMMON|FILE_BIN|FILE_READ|FILE_WRITE);
         if(m_lock==INVALID_HANDLE) { Status("Ownership lock unavailable"); return false; }
         if(!Load())
           {
            // Preserve an unreadable record for recovery; never replace it
            // with a guessed basket or allow new exposure.
            m_io_ok=false;
            m_record.phase=VG_RECOVERY;
            Status("RECOVERY REQUIRED: stored basket unreadable");
           }
        }
      m_cost_known=VGEstimateCost(symbol,TimeCurrent(),m_cost);
      return true;
     }

   void Shutdown()
     {
      if(m_lock!=INVALID_HANDLE) { FileClose(m_lock); m_lock=INVALID_HANDLE; }
     }

   void TradeChanged() { m_dirty=true; }
   string State() { return m_status; }
   VG_DIRECTION Direction() { return m_record.phase==VG_FLAT ? VG_NEUTRAL : m_record.plan.direction; }
   bool Flat() { return m_record.phase==VG_FLAT && m_io_ok; }

   // Protection/reconciliation runs even when market data are unavailable.
   // Return true only when the tick began and remains safely flat.
   bool Manage(const MqlTick &tick)
     {
      const bool was_flat=Flat();
      Reconcile(tick);
      if(m_record.phase==VG_RECOVERY) return false;
      if(m_record.phase==VG_FLAT)
        {
         if(OwnOrders()) { Recovery("unmatched order"); return false; }
         return was_flat && Flat();
        }
      if(m_live_count>0 && VGBoundaryReached(m_record.plan,
                            m_record.plan.direction==VG_BUY ? tick.bid : tick.ask))
         Closing("invalidation");
      if(m_record.phase==VG_CLOSING)
        { SendClose(tick); return false; }
      const double quote=(m_record.plan.direction==VG_BUY ? tick.bid : tick.ask);
      const double entry_quote=(m_record.plan.direction==VG_BUY ? tick.ask : tick.bid);
      if(m_record.plan.depth>0)
        {
         const int reached=VGReachedDepth(m_record.plan,entry_quote);
         if(reached>m_record.reached) { m_record.reached=reached; if(!Save()) Recovery("cannot persist structural depth"); }
        }
      double net;
      if(m_live_count>0 && m_config.loss_cap>0.0 && Project(quote,0.0,0.0,net) && net<=-m_config.loss_cap)
        { Closing("monetary loss cap"); SendClose(tick); return false; }
      if(m_live_count>0 && m_record.trailing_armed &&
         (m_record.plan.direction==VG_BUY ? quote<=m_record.trail_stop : quote>=m_record.trail_stop))
        { Closing("trailing stop"); SendClose(tick); return false; }
      if(m_record.phase!=VG_ACTIVE || m_record.pending_level>0 || OwnOrders())
        { m_add_baseline=false; return false; }
      double target;
      if(m_record.executed<=m_config.fixed_tp_max && FixedTarget(0.0,0.0,m_record.deepest,target) &&
         (m_record.plan.direction==VG_BUY ? quote>=target : quote<=target) &&
         Project(quote,0.0,0.0,net) && net>0.0)
        { Closing("fixed TP"); SendClose(tick); return false; }
      ManageTrailing(tick,quote);
      return false;
     }

   void Start(const MqlTick &tick,const VGEntrySignal &signal,const VGPivotLadder &ladder)
     {
      if(!Flat() || signal.direction==VG_NEUTRAL || !VGTradeAllowed() || OwnOrders()) return;
      VGPlan plan;
      if(!VGBuildPlan(ladder,signal,m_config,plan)) { Status("ENTRY BLOCKED: insufficient real pivots"); return; }
      m_record.plan=plan;
      const double quote=(plan.direction==VG_BUY ? tick.bid : tick.ask);
      if(VGBoundaryReached(plan,quote)) { Status("ENTRY BLOCKED: gap at invalidation"); return; }
      double volume,loss,margin;
      if(!Preflight(tick,1,signal.quote,volume,loss,margin))
        { Status("ENTRY BLOCKED: full plan infeasible (cost/TP/recovery/margin/loss)"); return; }
      if(!MQLInfoInteger(MQL_OPTIMIZATION))
         PrintFormat("VWAP Grid: planned depth=%d loss=%.2f margin=%.2f costs=%s",
                     plan.depth,loss,margin,m_cost_known ? "estimated" : "provisional");
      m_sequence++;
      m_record.identity=(long)tick.time_msc+m_sequence;
      m_record.phase=VG_OPENING;
      if(!SendEntry(tick,1,volume) && m_record.phase==VG_OPENING && m_record.pending_level==0)
        { ResetRecord(); if(!Save()) Recovery("cannot persist rejected entry"); }
     }

   void PauseAdds() { m_add_baseline=false; }

   // Called after Manage on the same tick, only with synchronized market data.
   // The later regime filter supplies the directional gate through allowed.
   void ConsiderAddition(const MqlTick &tick,const VGVWAPSnapshot &macro,const bool allowed)
     {
      if(m_record.phase!=VG_ACTIVE || m_record.pending_level>0 || !m_io_ok || m_record.trailing_armed ||
         m_record.deepest<1 || m_record.deepest>=m_record.plan.depth ||
         !allowed || !macro.valid || !VGTradeAllowed() || OwnOrders())
        { PauseAdds(); return; }
      const double midpoint=tick.bid+(tick.ask-tick.bid)*0.5;
      const bool aligned=(m_record.plan.direction==VG_BUY ? midpoint>macro.value : midpoint<macro.value);
      if(!aligned) { PauseAdds(); return; }
      const double quote=(m_record.plan.direction==VG_BUY ? tick.ask : tick.bid);
      if(!m_add_baseline)
        {
         m_add_baseline=true; m_previous_add=quote;
         return;
        }
      const int level=VGSelectCrossedAddition(m_record.plan,m_record.deepest,m_previous_add,quote);
      m_previous_add=quote;
      if(level==0) return;
      if(VGBoundaryReached(m_record.plan,m_record.plan.direction==VG_BUY ? tick.bid : tick.ask)) return;
      double volume,loss,margin;
      if(!Preflight(tick,level,quote,volume,loss,margin))
        { Status("ADDITION BLOCKED: remaining plan infeasible"); return; }
      if(!MQLInfoInteger(MQL_OPTIMIZATION))
         PrintFormat("VWAP Grid: level=%d volume=%.8f planned loss=%.2f margin=%.2f costs=%s",
                     level,volume,loss,margin,m_cost_known ? "estimated" : "provisional");
      SendEntry(tick,level,volume);
     }
  };

#endif
