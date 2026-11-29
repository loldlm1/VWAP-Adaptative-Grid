#ifndef VWAP_GRID_BASKET_MATH_MQH
#define VWAP_GRID_BASKET_MATH_MQH
#include "BrokerConstraints.mqh"

#define VG_MAX_MEMBERS 32
struct VGExposure
  {
   ulong ticket;
   ulong identifier;
   double volume;
   double price;
   double swap;
   double profit;
   double stop;
  };

bool VGProjectedProfit(const string symbol,const VG_DIRECTION direction,const double volume,
                        const double entry,const double exit_price,double &profit)
  {
   profit=0.0;
   return volume>0.0 && VGValidNumber(entry) && VGValidNumber(exit_price) &&
          OrderCalcProfit(VGOrderType(direction),symbol,volume,entry,exit_price,profit) &&
          VGValidNumber(profit);
  }

// Historical observations are a cost estimate, not a guarantee of exit fees.
bool VGEstimateCost(const string symbol,const datetime now,double &per_lot)
  {
   per_lot=0.0;
   if(!HistorySelect(now-90*86400,now)) return false;
   double volume=0.0,cost=0.0;
   int samples=0;
   for(int i=HistoryDealsTotal()-1;i>=0 && samples<100;i--)
     {
      const ulong deal=HistoryDealGetTicket(i);
      if(deal==0 || HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol ||
         HistoryDealGetInteger(deal,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
      const long type=HistoryDealGetInteger(deal,DEAL_TYPE);
      if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) continue;
      const double v=HistoryDealGetDouble(deal,DEAL_VOLUME);
      if(v<=0.0) continue;
      cost+=MathMax(0.0,-HistoryDealGetDouble(deal,DEAL_COMMISSION)-HistoryDealGetDouble(deal,DEAL_FEE));
      volume+=v;
      samples++;
     }
   if(volume<=0.0) return false;
   per_lot=cost/volume;
   return VGValidNumber(per_lot);
  }

bool VGPositionDealNet(const ulong identifier,double &net)
  {
   net=0.0;
   if(identifier==0 || !HistorySelectByPosition(identifier) || HistoryDealsTotal()==0) return false;
   for(int i=0;i<HistoryDealsTotal();i++)
     {
      const ulong deal=HistoryDealGetTicket(i);
      if(deal==0) return false;
      net+=HistoryDealGetDouble(deal,DEAL_PROFIT)+HistoryDealGetDouble(deal,DEAL_SWAP)+
           HistoryDealGetDouble(deal,DEAL_COMMISSION)+HistoryDealGetDouble(deal,DEAL_FEE);
     }
   return VGValidNumber(net);
  }

// A bit per executed structural level, not per deal or position.
int VGCountLevels(const int mask)
  {
   int count=0;
   for(int i=0;i<VG_MAX_PIVOTS;i++) if((mask&(1<<i))!=0) count++;
   return count;
  }

bool VGRegisterLevel(const int level,int &mask,int &deepest)
  {
   if(level<1 || level>VG_MAX_PIVOTS) return false;
   const int bit=1<<(level-1);
   if((mask&bit)!=0) return false;
   mask|=bit;
   deepest=(int)MathMax(deepest,level);
   return true;
  }

// A closure must be backed by deal history, not just an absent live ticket.
bool VGPositionLedger(const ulong identifier,double &net,double &remaining,bool &has_exit)
  {
   net=0.0; remaining=0.0; has_exit=false;
   if(identifier==0 || !HistorySelectByPosition(identifier) || HistoryDealsTotal()==0) return false;
   bool entry_seen=false;
   for(int i=0;i<HistoryDealsTotal();i++)
     {
      const ulong deal=HistoryDealGetTicket(i);
      if(deal==0) return false;
      net+=HistoryDealGetDouble(deal,DEAL_PROFIT)+HistoryDealGetDouble(deal,DEAL_SWAP)+
           HistoryDealGetDouble(deal,DEAL_COMMISSION)+HistoryDealGetDouble(deal,DEAL_FEE);
      const long kind=HistoryDealGetInteger(deal,DEAL_TYPE);
      if(kind!=DEAL_TYPE_BUY && kind!=DEAL_TYPE_SELL) continue;
      const double v=HistoryDealGetDouble(deal,DEAL_VOLUME);
      const long entry=HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(entry==DEAL_ENTRY_IN) { remaining+=v; entry_seen=true; }
      else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
        { remaining-=v; has_exit=true; }
      else return false; // Reversal is not a supported hedging basket event.
     }
   return entry_seen && VGValidNumber(net) && VGValidNumber(remaining) && remaining>=-1e-8;
  }

#endif
