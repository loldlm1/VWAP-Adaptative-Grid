#ifndef VWAP_GRID_STRUCTURAL_MEMORY_MQH
#define VWAP_GRID_STRUCTURAL_MEMORY_MQH
#include "BasketPlan.mqh"

#define VG_MEMORY_CAPACITY 1024
enum VG_STRUCTURAL_CAUSE { VG_STRUCTURAL_UNKNOWN=0, VG_STRUCTURAL_OTHER=1, VG_STRUCTURAL_SL=2, VG_STRUCTURAL_INTENT=3 };
struct VGStructuralCorridor
  {
   long origin,closed_ms;
   VG_DIRECTION direction;
   VG_STRUCTURAL_CAUSE cause;
   double entry,invalidation,rearm;
  };
struct VGStructuralMemory
  {
   int count;
   long last_identity,last_handoff;
   VGStructuralCorridor records[VG_MEMORY_CAPACITY];
  };

bool VGValidCorridor(const VGStructuralCorridor &c)
  {
   return c.origin>0 && c.closed_ms>0 && (c.cause==VG_STRUCTURAL_SL || c.cause==VG_STRUCTURAL_INTENT) &&
          VGValidNumber(c.entry) && VGValidNumber(c.invalidation) && VGValidNumber(c.rearm) &&
          c.entry>0.0 && c.invalidation>0.0 && c.rearm>0.0 &&
          (c.direction==VG_BUY ? c.invalidation<c.entry && c.entry<c.rearm :
           c.direction==VG_SELL && c.rearm<c.entry && c.entry<c.invalidation);
  }

bool VGMakeCorridor(const VGPlan &plan,const long origin,const long closed_ms,
                    const VG_STRUCTURAL_CAUSE cause,VGStructuralCorridor &out)
  {
   ZeroMemory(out);
   if(!VGValidGeometry(plan) || (plan.direction!=VG_BUY && plan.direction!=VG_SELL) ||
      plan.ladder.count<2 || plan.ladder.count>VG_MAX_PIVOTS || plan.start<0 || plan.start>=plan.ladder.count ||
      plan.invalidation_index<0 || plan.invalidation_index>=plan.ladder.count) return false;
   for(int i=0;i<plan.ladder.count;i++)
     if(!VGValidNumber(plan.ladder.prices[i]) || plan.ladder.prices[i]<=0.0 ||
        (i>0 && plan.ladder.prices[i]<=plan.ladder.prices[i-1])) return false;
   const int next=plan.start+(int)plan.direction;
   if(next<0 || next>=plan.ladder.count) return false;
   out.origin=origin; out.closed_ms=closed_ms; out.direction=plan.direction; out.cause=cause;
   out.entry=plan.ladder.prices[plan.start]; out.invalidation=VGInvalidation(plan); out.rearm=plan.ladder.prices[next];
   return VGValidCorridor(out);
  }

bool VGCorridorContains(const VGStructuralCorridor &c,const VG_DIRECTION dir,const double price)
  {
   return c.direction==dir && (dir==VG_BUY ? price>=c.invalidation && price<c.rearm :
                              dir==VG_SELL && price>c.rearm && price<=c.invalidation);
  }

bool VGMemoryBlocked(const VGStructuralMemory &m,const VG_DIRECTION dir,const double price)
  {
   if(m.count<0 || m.count>VG_MEMORY_CAPACITY) return true;
   for(int i=0;i<m.count;i++) if(VGCorridorContains(m.records[i],dir,price)) return true;
   return false;
  }

int VGMemoryBlockedMask(const VGStructuralMemory &m,const VG_DIRECTION dir,const double &prices[],const int count)
  {
   if(count<2 || count>VG_MAX_PIVOTS || count>ArraySize(prices)) return (1<<VG_MAX_PIVOTS)-1;
   int mask=0;
   for(int i=0;i<count;i++) if(VGMemoryBlocked(m,dir,prices[i])) mask|=1<<i;
   return mask;
  }

bool VGMemoryAdd(VGStructuralMemory &m,const VGStructuralCorridor &c)
  {
   if(!VGValidCorridor(c) || m.count<0 || m.count>VG_MEMORY_CAPACITY) return false;
   for(int i=0;i<m.count;i++) if(m.records[i].origin==c.origin)
     return m.records[i].direction==c.direction && m.records[i].entry==c.entry &&
            m.records[i].invalidation==c.invalidation && m.records[i].rearm==c.rearm &&
            m.records[i].closed_ms==c.closed_ms && m.records[i].cause==c.cause;
   if(c.origin<=m.last_handoff) return true; // Durable completed origin: never resurrect it.
   if(m.count==VG_MEMORY_CAPACITY || (m.count>0 && c.origin<=m.records[m.count-1].origin)) return false;
   m.records[m.count++]=c;
   if(c.origin>m.last_identity) m.last_identity=c.origin;
   return true;
  }

bool VGCorridorRecovered(const VGStructuralCorridor &c,const double bid,const double ask,const long observed_ms)
  {
   return observed_ms>c.closed_ms && VGValidQuote(bid,ask) && bid>0.0 && ask>0.0 &&
          (c.direction==VG_BUY ? bid>=c.rearm : ask<=c.rearm);
  }

// Same-millisecond quotes retain callback delivery order; rearm itself is idempotent.
bool VGObserveStructuralQuote(const MqlTick &tick,long &last_observed_ms)
  {
   if(tick.time_msc<=0 || tick.time_msc<last_observed_ms ||
      !VGValidQuote(tick.bid,tick.ask) || tick.bid<=0 || tick.ask<=0) return false;
   last_observed_ms=tick.time_msc;
   return true;
  }

int VGMemoryRearm(VGStructuralMemory &m,const double bid,const double ask,const long observed_ms)
  {
   if(m.count<0 || m.count>VG_MEMORY_CAPACITY) return 0;
   int kept=0,removed=0;
   for(int i=0;i<m.count;i++)
     {
      if(VGCorridorRecovered(m.records[i],bid,ask,observed_ms)) { removed++; continue; }
      if(kept!=i) m.records[kept]=m.records[i];
      kept++;
     }
   for(int i=kept;i<m.count;i++) ZeroMemory(m.records[i]);
   m.count=kept;
   return removed;
  }

// Session-only quote ordering; never written into a durable state envelope.
class CVGStructuralQuotes
  {
private:
   MqlTick m_last;
   bool m_fresh;
   int m_count;
   VGStructuralCorridor m_origins[VG_MEMORY_CAPACITY];
   MqlTick m_closures[VG_MEMORY_CAPACITY];
   bool m_earlier_callback[VG_MEMORY_CAPACITY];
public:
   void Reset() { ZeroMemory(m_last); m_fresh=false; m_count=0; }
   // Called once at the outer Manage boundary, never by an internal reconciliation.
   void BeginTick()
     {
      m_fresh=false;
      for(int i=0;i<m_count;i++) m_earlier_callback[i]=true;
     }
   void Committed(const VGStructuralCorridor &corridor,const MqlTick &tick)
     {
      if(!VGValidCorridor(corridor) || tick.time_msc!=corridor.closed_ms ||
         tick.time_msc<m_last.time_msc || !VGValidQuote(tick.bid,tick.ask) || tick.bid<=0 || tick.ask<=0) return;
      for(int i=0;i<m_count;i++) if(m_origins[i].origin==corridor.origin) return;
      if(m_count>=VG_MEMORY_CAPACITY) return;
      m_origins[m_count]=corridor; m_closures[m_count]=tick; m_earlier_callback[m_count++]=false;
      m_fresh=false; // Keep the last observation: older independent origins may still recover.
     }
   bool Observe(const MqlTick &tick)
     {
      m_fresh=false;
      if(tick.time_msc<=0 || tick.time_msc<m_last.time_msc ||
         !VGValidQuote(tick.bid,tick.ask) || tick.bid<=0 || tick.ask<=0 ||
         (tick.time_msc==m_last.time_msc && tick.bid==m_last.bid && tick.ask==m_last.ask)) return false;
      int kept=0;
      for(int i=0;i<m_count;i++) if(m_origins[i].closed_ms>=tick.time_msc)
        {
         m_origins[kept]=m_origins[i]; m_closures[kept]=m_closures[i];
         m_earlier_callback[kept++]=m_earlier_callback[i];
        }
      m_count=kept; m_last=tick; m_fresh=true;
      return true;
     }
   bool Recovered(const VGStructuralCorridor &corridor,const MqlTick &tick)
     {
      if(!m_fresh || tick.time_msc!=m_last.time_msc || tick.bid!=m_last.bid || tick.ask!=m_last.ask) return false;
      if(VGCorridorRecovered(corridor,tick.bid,tick.ask,tick.time_msc)) return true;
      if(tick.time_msc!=corridor.closed_ms || !VGValidCorridor(corridor) ||
         !(corridor.direction==VG_BUY ? tick.bid>=corridor.rearm : tick.ask<=corridor.rearm)) return false;
      for(int i=0;i<m_count;i++)
        {
         const VGStructuralCorridor c=m_origins[i];
         if(m_earlier_callback[i] && c.origin==corridor.origin && c.closed_ms==corridor.closed_ms && c.direction==corridor.direction &&
            c.cause==corridor.cause && c.entry==corridor.entry && c.invalidation==corridor.invalidation &&
            c.rearm==corridor.rearm)
            return tick.bid!=m_closures[i].bid || tick.ask!=m_closures[i].ask;
        }
      return false;
     }
   int Rearm(VGStructuralMemory &memory,const MqlTick &tick)
     {
      if(memory.count<0 || memory.count>VG_MEMORY_CAPACITY) return 0;
      int kept=0,removed=0;
      for(int i=0;i<memory.count;i++)
        {
         if(Recovered(memory.records[i],tick)) { removed++; continue; }
         memory.records[kept++]=memory.records[i];
        }
      for(int i=kept;i<memory.count;i++) ZeroMemory(memory.records[i]);
      memory.count=kept;
      return removed;
     }
   void Released(const long origin)
     {
      for(int i=0;i<m_count;i++) if(m_origins[i].origin==origin)
        {
         for(int j=i+1;j<m_count;j++)
           {
            m_origins[j-1]=m_origins[j]; m_closures[j-1]=m_closures[j];
            m_earlier_callback[j-1]=m_earlier_callback[j];
           }
         m_count--; return;
        }
     }
  };

bool VGValidateMemory(const VGStructuralMemory &m)
  {
   if(m.count<0 || m.count>VG_MEMORY_CAPACITY || m.last_handoff<0 || m.last_identity<m.last_handoff) return false;
   for(int i=0;i<m.count;i++)
     {
      if(!VGValidCorridor(m.records[i]) || m.records[i].origin>m.last_identity) return false;
      if(i>0 && m.records[i].origin<=m.records[i-1].origin) return false;
     }
   return true;
  }
#endif
