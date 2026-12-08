#ifndef VWAP_GRID_MARKET_DATA_MQH
#define VWAP_GRID_MARKET_DATA_MQH
#include "VWAP.mqh"
#include "Pivots.mqh"
#include "ExtendedGeometry.mqh"

// Native adapter: one M1 history window feeds both anchored accumulators.
// The current M1 bar is read only as a synchronization sentinel, not a sample.
class CVGMarketData
  {
private:
   VGVWAPPair m_pair;
   VGPivotLadder m_ladder;
   VGExtendedLadder m_extended;
   MqlRates m_rates[];
   MqlRates m_checkpoint;
   datetime m_minute,m_first,m_last_attempt,m_pivot_first;
   long m_count,m_pivot_count;
   bool m_loaded,m_have_checkpoint,m_pivots_loaded;

   bool SameClosedBar(const MqlRates &a,const MqlRates &b)
     {
      return a.time==b.time && a.high==b.high && a.low==b.low &&
             a.close==b.close && a.tick_volume==b.tick_volume;
     }

   bool LoadClosed(const string symbol,const VGConfig &c,const datetime minute)
     {
      const datetime anchor=VGAnchor(minute,c.macro_tf);
      const datetime first=(datetime)SeriesInfoInteger(symbol,PERIOD_M1,SERIES_FIRSTDATE);
      const long count=SeriesInfoInteger(symbol,PERIOD_M1,SERIES_BARS_COUNT);
      bool rebuild=(!m_loaded || !m_have_checkpoint ||
                    VGAnchor(m_minute,c.macro_tf)!=anchor ||
                    first<m_first || count<m_count || m_minute>minute);
      for(int attempt=0;attempt<2;attempt++)
        {
         const datetime start=(rebuild ? anchor : m_pair.last_closed);
         const int n=CopyRates(symbol,PERIOD_M1,start,minute,m_rates);
         const datetime actual_first=(datetime)SeriesInfoInteger(symbol,PERIOD_M1,SERIES_FIRSTDATE);
         const long actual_count=SeriesInfoInteger(symbol,PERIOD_M1,SERIES_BARS_COUNT);
         if(n<=0 || !SeriesInfoInteger(symbol,PERIOD_M1,SERIES_SYNCHRONIZED) ||
            actual_first<=0 || actual_first>anchor || m_rates[n-1].time!=minute ||
            (datetime)SeriesInfoInteger(symbol,PERIOD_M1,SERIES_LASTBAR_DATE)!=minute)
            return false;
         if(!rebuild)
           {
            // If history grew at its left edge, the overlap changed, or the
            // reported number of new bars disagrees, rebuild the active anchor.
            const long added=(long)n-2;
            const bool count_changed=(actual_first==m_first && actual_count-m_count!=added);
            if(n<2 || !SameClosedBar(m_rates[0],m_checkpoint) ||
               actual_first<m_first || actual_count<m_count || count_changed)
              {
               rebuild=true;
               continue;
              }
           }
         VGVWAPPair next;
         if(rebuild) VGResetPair(next);
         else next=m_pair;
         if(!VGApplyClosedBars(next,m_rates,n,minute,c.macro_tf,c.pivot_tf)) return false;
         m_pair=next;
         m_minute=minute;
         m_first=actual_first;
         m_count=actual_count;
         m_have_checkpoint=(n>=2);
         if(m_have_checkpoint) m_checkpoint=m_rates[n-2];
         m_loaded=true;
         return true;
        }
      return false;
     }

   bool LoadPivots(const string symbol,const VGConfig &c,const datetime anchor)
     {
      MqlRates bars[2];
      const int n=CopyRates(symbol,c.pivot_tf,0,2,bars);
      if(n!=2 || !SeriesInfoInteger(symbol,c.pivot_tf,SERIES_SYNCHRONIZED) ||
         bars[1].time!=anchor ||
         (datetime)SeriesInfoInteger(symbol,c.pivot_tf,SERIES_LASTBAR_DATE)!=anchor) return false;
      const double tick_size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
      if(c.planning_policy==ADAPTIVE_17)
        {
         if(!VGBuildExtendedLadder(bars[0],anchor,tick_size,m_extended)) return false;
         VGClearLadder(m_ladder);
         m_ladder.period=m_extended.period; m_ladder.source=m_extended.source; m_ladder.count=m_extended.count;
         for(int i=0;i<m_ladder.count;i++) m_ladder.prices[i]=m_extended.prices[i];
        }
      else if(!VGBuildLadder(bars[0],anchor,c.pivot_type,tick_size,m_ladder)) return false;
      m_pivot_first=(datetime)SeriesInfoInteger(symbol,c.pivot_tf,SERIES_FIRSTDATE);
      m_pivot_count=SeriesInfoInteger(symbol,c.pivot_tf,SERIES_BARS_COUNT);
      m_pivots_loaded=true;
      return true;
     }

public:
   CVGMarketData(void) { Reset(); }
   void Reset(void)
     {
      VGResetPair(m_pair);
      VGClearLadder(m_ladder);
      ZeroMemory(m_extended);
      ZeroMemory(m_checkpoint);
      ArraySetAsSeries(m_rates,false);
      m_minute=0;
      m_first=0;
      m_last_attempt=0;
      m_pivot_first=0;
      m_count=0;
      m_pivot_count=0;
      m_loaded=false;
      m_have_checkpoint=false;
      m_pivots_loaded=false;
     }

   void ExtendedSnapshot(VGExtendedLadder &out) { out=m_extended; }
   datetime LastClosedM1(void) { return m_loaded ? m_pair.last_closed : 0; }

   bool Refresh(const string symbol,const VGConfig &c,const datetime now,
                VGVWAPSnapshot &macro,VGVWAPSnapshot &micro,VGPivotLadder &ladder)
     {
      macro.valid=false;
      micro.valid=false;
      VGClearLadder(ladder);
      const datetime minute=VGAnchor(now,PERIOD_M1);
      const datetime pivot_anchor=VGAnchor(now,c.pivot_tf);
      if(minute<=0 || pivot_anchor<=0) return false;
      if(!SeriesInfoInteger(symbol,PERIOD_M1,SERIES_SYNCHRONIZED)) m_loaded=false;
      if(!SeriesInfoInteger(symbol,c.pivot_tf,SERIES_SYNCHRONIZED)) m_pivots_loaded=false;
      if(m_loaded && m_minute==minute)
        {
         if((datetime)SeriesInfoInteger(symbol,PERIOD_M1,SERIES_LASTBAR_DATE)!=minute ||
            (datetime)SeriesInfoInteger(symbol,PERIOD_M1,SERIES_FIRSTDATE)!=m_first ||
            SeriesInfoInteger(symbol,PERIOD_M1,SERIES_BARS_COUNT)!=m_count) m_loaded=false;
        }
      if(m_pivots_loaded && m_ladder.period==pivot_anchor)
        {
         if((datetime)SeriesInfoInteger(symbol,c.pivot_tf,SERIES_LASTBAR_DATE)!=pivot_anchor ||
            (datetime)SeriesInfoInteger(symbol,c.pivot_tf,SERIES_FIRSTDATE)!=m_pivot_first ||
            SeriesInfoInteger(symbol,c.pivot_tf,SERIES_BARS_COUNT)!=m_pivot_count) m_pivots_loaded=false;
        }
      const bool need_m1=(!m_loaded || m_minute!=minute);
      const bool need_pivot=(!m_pivots_loaded || m_ladder.period!=pivot_anchor);
      const bool attempt=(m_last_attempt!=now);
      if((need_m1 || need_pivot) && attempt) m_last_attempt=now;
      // A valid macro snapshot is useful to an existing frozen basket even
      // when the new micro anchor or current (unfrozen) ladder is unavailable.
      if(need_m1 && (!attempt || !LoadClosed(symbol,c,minute)))
        {
         m_loaded=false;
         return false;
        }
      VGSnapshot(m_pair.macro,now,c.macro_tf,macro);
      VGSnapshot(m_pair.micro,now,c.pivot_tf,micro);
      if(need_pivot && (!attempt || !LoadPivots(symbol,c,pivot_anchor)))
        {
         m_pivots_loaded=false;
         return false;
        }
      if(!macro.valid || !micro.valid || !m_pivots_loaded) return false;
      ladder=m_ladder;
      if(c.planning_policy==ADAPTIVE_17)
         VGClassifyExtended(micro,now,c.pivot_tf,c.deviation,m_extended);
      return true;
     }
  };

#endif
