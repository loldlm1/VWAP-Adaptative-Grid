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

enum VG_COST_QUALITY { VG_COST_UNAVAILABLE=0, VG_COST_PROVISIONAL=1, VG_COST_KNOWN=2 };

struct VGCostEvidence
  {
   string symbol,server,currency,source;
   datetime from,until,as_of;
   double entry_rate,exit_rate;
  };

// A supplied cost schedule is modeled evidence, never actual deal history.
// A malformed rate must not be interpreted by StringToDouble as zero.
bool VGCostDecimal(const string text,const bool integer,double &value)
  {
   value=EMPTY_VALUE;
   const int n=StringLen(text);
   if(n<1 || n>24) return false;
   bool dot=false,digit=false;
   for(int i=0;i<n;i++)
     {
      const ushort c=StringGetCharacter(text,i);
      if(c>=48 && c<=57) { digit=true; continue; }
      if(c==46 && !integer && !dot) { dot=true; continue; }
      return false;
     }
   if(!digit) return false;
   value=StringToDouble(text);
   return VGValidNumber(value) && value>=0.0;
  }

bool VGParseCostEvidence(const string line,VGCostEvidence &out)
  {
   ZeroMemory(out);
   string fields[];
   if(StringSplit(line,59,fields)!=10 || fields[0]!="VG_COST_V1" ||
      fields[1]=="" || fields[2]=="" || fields[3]=="" || fields[9]=="" ||
      StringLen(fields[9])>160) return false;
   double from,until,as_of,entry,exit_rate;
   if(!VGCostDecimal(fields[4],true,from) || !VGCostDecimal(fields[5],true,until) ||
      !VGCostDecimal(fields[6],true,as_of) || !VGCostDecimal(fields[7],false,entry) ||
      !VGCostDecimal(fields[8],false,exit_rate) || from<=0.0 || until<=from ||
      as_of<=0.0 || as_of>from || until>32503680000.0) return false;
   out.symbol=fields[1]; out.server=fields[2]; out.currency=fields[3]; out.source=fields[9];
   out.from=(datetime)from; out.until=(datetime)until; out.as_of=(datetime)as_of;
   out.entry_rate=entry; out.exit_rate=exit_rate;
   return true;
  }

bool VGCostEvidenceRate(const VGCostEvidence &e,const string symbol,const string server,
                        const string currency,const datetime now,double &rate)
  {
   rate=EMPTY_VALUE;
   if(e.symbol!=symbol || e.server!=server || e.currency!=currency || e.source=="" ||
      e.as_of<=0 || e.as_of>e.from || now<e.from || now>=e.until || now<e.as_of ||
      !VGValidNumber(e.entry_rate) || !VGValidNumber(e.exit_rate) || e.entry_rate<0.0 || e.exit_rate<0.0) return false;
   // Existing projection seam uses one rate per side; use the larger of the
   // two supplied rates conservatively, without adding an arbitrary buffer.
   rate=MathMax(e.entry_rate,e.exit_rate);
   return true;
  }

bool VGReadTesterCostEvidence(VGCostEvidence &out)
  {
   ZeroMemory(out);
   if(!MQLInfoInteger(MQL_TESTER)) return false;
   const int handle=FileOpen("VWAPGrid_CostEvidence.txt",FILE_COMMON|FILE_READ|FILE_TXT|FILE_ANSI|FILE_SHARE_READ,0,CP_UTF8);
   if(handle==INVALID_HANDLE) return false;
   const string line=FileReadString(handle);
   const bool valid=FileIsEnding(handle) && VGParseCostEvidence(line,out);
   FileClose(handle);
   return valid;
  }

// Use only deal information at or before the decision time. Require actual
// observed entry AND exit charges, including explicitly recorded zeroes.
bool VGEstimateCost17(const string symbol,const datetime now,double &per_lot)
  {
   per_lot=EMPTY_VALUE;
   if(now<=0 || !HistorySelect(now-90*86400,now)) return false;
   double volume[2],cost[2]; int samples[2];
   ArrayInitialize(volume,0.0); ArrayInitialize(cost,0.0); ArrayInitialize(samples,0);
   for(int i=HistoryDealsTotal()-1;i>=0 && (samples[0]<100 || samples[1]<100);i--)
     {
      const ulong deal=HistoryDealGetTicket(i);
      if(deal==0 || HistoryDealGetString(deal,DEAL_SYMBOL)!=symbol || HistoryDealGetInteger(deal,DEAL_TIME)>now) continue;
      const long type=HistoryDealGetInteger(deal,DEAL_TYPE),entry=HistoryDealGetInteger(deal,DEAL_ENTRY);
      if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) continue;
      const int side=entry==DEAL_ENTRY_IN ? 0 : (entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY ? 1 : -1);
      if(side<0 || samples[side]>=100) continue;
      double v,commission,fee;
      if(!HistoryDealGetDouble(deal,DEAL_VOLUME,v) || !HistoryDealGetDouble(deal,DEAL_COMMISSION,commission) ||
         !HistoryDealGetDouble(deal,DEAL_FEE,fee) || !VGValidNumber(v) || v<=0.0 ||
         !VGValidNumber(commission) || !VGValidNumber(fee)) return false;
      volume[side]+=v; cost[side]+=MathMax(0.0,-commission)+MathMax(0.0,-fee); samples[side]++;
     }
   if(volume[0]<=0.0 || volume[1]<=0.0) return false;
   per_lot=MathMax(cost[0]/volume[0],cost[1]/volume[1]);
   return VGValidNumber(per_lot) && per_lot>=0.0;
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

bool VGRegisterLevel(const VGPlan &plan,const int level,int &mask,int &deepest)
  {
   if(!VGLevelSelected(plan,level)) return false;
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
