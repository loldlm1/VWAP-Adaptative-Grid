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
   int member_count;
   ulong ids[VG_MAX_MEMBERS];
   double volumes[VG_MAX_MEMBERS];
   int pending_level;
   ulong pending_order;
   ulong close_ticket;
   ulong close_order;
   double close_volume;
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
   datetime m_retry;
   long m_sequence;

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
      m_record.schema=1;
      m_record.phase=VG_FLAT;
      m_live_count=0;
      m_deal_net=0.0;
      m_net_known=true;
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
      if(bytes!=sizeof(stored) || stored.schema!=1 || stored.phase<VG_FLAT ||
         stored.phase>VG_RECOVERY || stored.member_count<0 || stored.member_count>VG_MAX_MEMBERS)
         return false;
      if(stored.phase!=VG_FLAT &&
         (stored.plan.ladder.count<2 || stored.plan.ladder.count>VG_MAX_PIVOTS ||
          stored.plan.depth<1 || stored.plan.depth>VG_MAX_PIVOTS ||
          stored.plan.invalidation_index<0 || stored.plan.invalidation_index>=stored.plan.ladder.count ||
          stored.plan.start<0 || stored.plan.start>=stored.plan.ladder.count ||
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
      Save();
      Status("RECOVERY REQUIRED: "+reason);
     }

   void Closing(const string reason)
     {
      if(m_record.phase!=VG_CLOSING)
        {
         m_record.phase=VG_CLOSING;
         Save();
        }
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

   bool FixedTarget(const double volume,const double entry,const double current_exit,double &target)
     {
      target=EMPTY_VALUE;
      const int dir=(int)m_record.plan.direction;
      const int start=m_record.plan.start;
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
      if(!Save()) { Recovery("cannot persist entry intent"); return false; }
      const bool sent=OrderSend(req,res);
      m_record.pending_order=res.order;
      if(VGDefiniteReject(res.retcode) && res.deal==0 && res.order==0)
        {
         m_record.pending_level=0;
         if(m_record.member_count==0) ResetRecord();
         Save();
         Status("ENTRY REJECTED: "+res.comment);
         return false;
        }
      // Transport failure and nonterminal outcomes are deliberately not retried.
      if(!Save()) Recovery("cannot persist execution result");
      else Status(sent ? "ENTRY RECONCILING" : "ENTRY RESULT UNKNOWN");
      m_dirty=true;
      return true;
     }

   void SendClose(const MqlTick &tick)
     {
      if(!VGTradeAllowed() || m_live_count<=0 || tick.time<=m_retry) return;
      if(m_record.close_ticket!=0)
        {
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
      if(!Save()) { Status("CLOSING: persistence failure"); return; }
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
            PositionGetString(POSITION_COMMENT)==EntryTag(m_record.pending_level))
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
         m_record.executed++;
         m_record.deepest=(int)MathMax(m_record.deepest,m_record.pending_level);
         m_record.phase=VG_ACTIVE;
         m_dirty=true;
        }
      if(m_record.pending_level>0 && !OwnOrders() &&
         (filled || (m_record.deepest==m_record.pending_level && m_live_count>0)))
        { m_record.pending_level=0; m_record.pending_order=0; changed=true; }
      if(changed) { m_dirty=true; if(!Save()) Recovery("cannot persist reconciled fills"); }
      if(unmatched) { Recovery("unmatched symbol/magic exposure"); return; }
      if(m_dirty) RefreshCosts();
      if(filled) m_cost_known=VGEstimateCost(m_symbol,tick.time,m_cost);
      if(m_live_count>0 && (unprotected || unexpected))
         Closing(unprotected ? "missing or weakened broker SL" : "unexpected position closure");
      if(m_live_count==0 && m_record.member_count>0 && m_record.pending_level==0 && !OwnOrders())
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
      m_retry=0; m_sequence=0; m_status="";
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
         if(!Load()) { Recovery("stored basket unreadable"); }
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
      if(m_record.phase!=VG_ACTIVE || m_record.pending_level>0 || OwnOrders()) return false;
      const double quote=(m_record.plan.direction==VG_BUY ? tick.bid : tick.ask);
      double net;
      if(m_config.loss_cap>0.0 && Project(quote,0.0,0.0,net) && net<=-m_config.loss_cap)
        { Closing("monetary loss cap"); SendClose(tick); return false; }
      double target;
      if(m_record.executed<=m_config.fixed_tp_max && FixedTarget(0.0,0.0,quote,target) &&
         (m_record.plan.direction==VG_BUY ? quote>=target : quote<=target) &&
         Project(quote,0.0,0.0,net) && net>0.0)
        { Closing("fixed TP"); SendClose(tick); return false; }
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
      double target;
      if(m_config.fixed_tp_max>0 && !FixedTarget(m_base,signal.quote,quote,target))
        { Status("ENTRY BLOCKED: no profitable real TP"); return; }
      m_sequence++;
      m_record.identity=(long)tick.time_msc+m_sequence;
      m_record.phase=VG_OPENING;
      if(!SendEntry(tick,1,m_base) && m_record.phase==VG_OPENING && m_record.pending_level==0)
        { ResetRecord(); if(!Save()) Recovery("cannot persist rejected entry"); }
     }
  };

#endif
