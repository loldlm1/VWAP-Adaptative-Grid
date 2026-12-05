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

bool VGCostEvidenceRates(const VGCostEvidence &e,const string symbol,const string server,
                         const string currency,const datetime now,double &entry,double &exit_rate)
  {
   entry=EMPTY_VALUE; exit_rate=EMPTY_VALUE;
   if(e.symbol!=symbol || e.server!=server || e.currency!=currency || e.source=="" ||
      e.as_of<=0 || e.as_of>e.from || now<e.from || now>=e.until || now<e.as_of ||
      !VGValidNumber(e.entry_rate) || !VGValidNumber(e.exit_rate) || e.entry_rate<0.0 || e.exit_rate<0.0) return false;
   entry=e.entry_rate; exit_rate=e.exit_rate;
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

// Observed entry and exit charges are independent; paid entry costs live in
// the actual ledger. Use the maximum recent per-lot charge on each side so
// newer higher charges are not diluted by the average of older deals.
struct VGCostObservations
  {
   int entry_samples,exit_samples;
   double entry_rate,exit_rate;
  };

bool VGObserveCost(VGCostObservations &obs,const bool entry,const double volume,
                   const double commission,const double fee)
  {
   if(!VGValidNumber(volume) || volume<=0.0 || !VGValidNumber(commission) || !VGValidNumber(fee)) return false;
   const double rate=(MathMax(0.0,-commission)+MathMax(0.0,-fee))/volume;
   if(!VGValidNumber(rate)) return false;
   if(entry) { obs.entry_samples++; obs.entry_rate=MathMax(obs.entry_rate,rate); }
   else { obs.exit_samples++; obs.exit_rate=MathMax(obs.exit_rate,rate); }
   return true;
  }

// False means unavailable/invalid history, not merely no observations.
// A successful empty query is sufficient for explicitly provisional bootstrap.
bool VGReadCostObservations(const string symbol,const datetime now,VGCostObservations &obs)
  {
   ZeroMemory(obs);
   if(now<=0 || !HistorySelect((datetime)MathMax(0.0,(double)now-90.0*86400.0),now)) return false;
   for(int i=HistoryDealsTotal()-1;i>=0 && (obs.entry_samples<100 || obs.exit_samples<100);i--)
     {
      const ulong deal=HistoryDealGetTicket(i);
      string deal_symbol;
      if(deal==0 || !HistoryDealGetString(deal,DEAL_SYMBOL,deal_symbol)) return false;
      if(deal_symbol!=symbol) continue;
      long type,entry,time;
      if(!HistoryDealGetInteger(deal,DEAL_TYPE,type) || !HistoryDealGetInteger(deal,DEAL_TIME,time)) return false;
      if(time>now) continue;
      if(type!=DEAL_TYPE_BUY && type!=DEAL_TYPE_SELL) continue;
      if(!HistoryDealGetInteger(deal,DEAL_ENTRY,entry)) return false;
      const bool incoming=(entry==DEAL_ENTRY_IN);
      if(!incoming && entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY) return false;
      if((incoming ? obs.entry_samples : obs.exit_samples)>=100) continue;
      double v,commission,fee;
      if(!HistoryDealGetDouble(deal,DEAL_VOLUME,v) || !HistoryDealGetDouble(deal,DEAL_COMMISSION,commission) ||
         !HistoryDealGetDouble(deal,DEAL_FEE,fee) || !VGObserveCost(obs,incoming,v,commission,fee)) return false;
     }
   return true;
  }

void VGResolveCostModel(const bool history_valid,const VGCostObservations &obs,const bool tariff,
                        const double tariff_entry,const double tariff_exit,double &entry,double &exit_rate,
                        VG_COST_QUALITY &quality,string &source)
  {
   entry=0.0; exit_rate=0.0; quality=VG_COST_UNAVAILABLE; source="INVALID_HISTORY";
   if(!history_valid || obs.entry_samples<0 || obs.exit_samples<0 ||
      !VGValidNumber(obs.entry_rate) || !VGValidNumber(obs.exit_rate) || obs.entry_rate<0.0 || obs.exit_rate<0.0) return;
   const bool has_entry=obs.entry_samples>0,has_exit=obs.exit_samples>0;
   if(tariff && (!VGValidNumber(tariff_entry) || !VGValidNumber(tariff_exit) || tariff_entry<0.0 || tariff_exit<0.0))
     { source="INVALID_TARIFF"; return; }
   entry=has_entry ? obs.entry_rate : (has_exit ? obs.exit_rate : 0.0);
   exit_rate=has_exit ? obs.exit_rate : (has_entry ? obs.entry_rate : 0.0);
   quality=(has_entry && has_exit ? VG_COST_KNOWN : VG_COST_PROVISIONAL);
   source=(has_entry && has_exit ? "TWO_SIDED_HISTORY" : (has_entry || has_exit ? "ONE_SIDED_HISTORY" : "NO_OBSERVATIONS"));
   if(tariff)
     { entry=MathMax(entry,tariff_entry); exit_rate=MathMax(exit_rate,tariff_exit); source+="_AND_TESTER_EVIDENCE"; }
   if(!VGValidNumber(entry+exit_rate))
     { entry=0.0; exit_rate=0.0; quality=VG_COST_UNAVAILABLE; source="INVALID_RATES"; }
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

// A failed deal property read must not masquerade as an observed zero.
bool VGReadDealNet(const ulong deal,double &net)
  {
   net=0.0;
   double profit,swap,commission,fee;
   if(deal==0 || !HistoryDealGetDouble(deal,DEAL_PROFIT,profit) ||
      !HistoryDealGetDouble(deal,DEAL_SWAP,swap) || !HistoryDealGetDouble(deal,DEAL_COMMISSION,commission) ||
      !HistoryDealGetDouble(deal,DEAL_FEE,fee) || !VGValidNumber(profit) || !VGValidNumber(swap) ||
      !VGValidNumber(commission) || !VGValidNumber(fee)) return false;
   net=profit+swap+commission+fee;
   return VGValidNumber(net);
  }

bool VGPositionDealNet(const ulong identifier,double &net)
  {
   net=0.0;
   if(identifier==0 || !HistorySelectByPosition(identifier) || HistoryDealsTotal()==0) return false;
   for(int i=0;i<HistoryDealsTotal();i++)
     {
      const ulong deal=HistoryDealGetTicket(i);
      double deal_net;
      if(!VGReadDealNet(deal,deal_net)) return false;
      net+=deal_net;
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
      double deal_net;
      if(!VGReadDealNet(deal,deal_net)) return false;
      net+=deal_net;
      long kind,entry;
      if(!HistoryDealGetInteger(deal,DEAL_TYPE,kind)) return false;
      if(kind!=DEAL_TYPE_BUY && kind!=DEAL_TYPE_SELL) continue;
      double v;
      if(!HistoryDealGetDouble(deal,DEAL_VOLUME,v) || !VGValidNumber(v) || v<=0.0 ||
         !HistoryDealGetInteger(deal,DEAL_ENTRY,entry)) return false;
      if(entry==DEAL_ENTRY_IN) { remaining+=v; entry_seen=true; }
      else if(entry==DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY)
        { remaining-=v; has_exit=true; }
      else return false; // Reversal is not a supported hedging basket event.
     }
   return entry_seen && VGValidNumber(net) && VGValidNumber(remaining) && remaining>=-1e-8;
  }

#endif
