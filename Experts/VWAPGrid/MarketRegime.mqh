#ifndef VWAP_GRID_MARKET_REGIME_MQH
#define VWAP_GRID_MARKET_REGIME_MQH
#include "VWAP.mqh"

#define VG_REGIME_SESSIONS 60
#define VG_REGIME_MIN_SAMPLES 20
#define VG_REGIME_SLOTS 1440

struct VGRegimeDecision
  {
   bool known;
   bool frozen;
   int normal_count;
   double adverse_ker;
   double expansion;
   double p80;
   int samples;
   datetime observed_bar; // Source of the last comparable regime observation.
  };

void VGRegimeUnknown(VGRegimeDecision &state)
  {
   state.known=false;
   state.normal_count=0; state.observed_bar=0;
  }

bool VGNearestRank80(const double &values[],const int count,double &value)
  {
   value=EMPTY_VALUE;
   if(count<1 || count>VG_REGIME_SESSIONS || count>ArraySize(values)) return false;
   double sorted[VG_REGIME_SESSIONS];
   ArrayInitialize(sorted,EMPTY_VALUE);
   for(int i=0;i<count;i++)
     {
      if(!VGValidNumber(values[i])) return false;
      sorted[i]=values[i];
     }
   ArraySort(sorted);
   value=sorted[(int)MathCeil(0.8*count)-1];
   return true;
  }

bool VGSignedKER(const double &closes[],const int count,double &value)
  {
   value=0.0;
   if(count<11 || count>ArraySize(closes)) return false;
   double distance=0.0;
   for(int i=count-11;i<count;i++)
     {
      if(!VGValidNumber(closes[i])) return false;
      if(i>count-11) distance+=MathAbs(closes[i]-closes[i-1]);
     }
   if(!VGValidNumber(distance)) return false;
   if(distance==0.0) return true;
   value=(closes[count-1]-closes[count-11])/distance;
   return VGValidNumber(value);
  }

void VGRegimeObserve(VGRegimeDecision &state,const VG_DIRECTION direction,
                     const double signed_ker,const double expansion,
                     const double percentile,const int samples)
  {
   if(samples<VG_REGIME_MIN_SAMPLES || !VGValidNumber(signed_ker) ||
      MathAbs(signed_ker)>1.00000001 || !VGValidNumber(expansion) ||
      !VGValidNumber(percentile))
     { VGRegimeUnknown(state); return; }
   state.known=true;
   state.adverse_ker=MathMax(0.0,-(double)direction*signed_ker);
   state.expansion=expansion;
   state.p80=percentile;
   state.samples=samples;
   const bool adverse=state.adverse_ker>=0.60 && expansion>0.0 && expansion>percentile;
   if(adverse)
     { state.frozen=true; state.normal_count=0; }
   else if(state.frozen)
     {
      state.normal_count++;
      if(state.normal_count>=2) { state.frozen=false; state.normal_count=0; }
     }
   else state.normal_count=0;
  }

// Each ring row is one completed broker-calendar trading day. Only
// comparable same-clock slots contribute; missing slots stay EMPTY_VALUE.
class CVGMarketRegime
  {
private:
   bool m_enabled,m_loaded,m_day_seen,m_have_bw;
   ENUM_TIMEFRAMES m_pivot,m_micro;
   int m_seconds,m_head,m_days,m_close_count;
   datetime m_day,m_cutoff,m_cursor,m_bar,m_previous_bar,m_previous_anchor;
   datetime m_bad_anchor,m_first,m_attempt;
   double m_history[VG_REGIME_SESSIONS*VG_REGIME_SLOTS];
   double m_today[VG_REGIME_SLOTS];
   double m_closes[11],m_close,m_previous_bw;
   VGWeightedVWAP m_weighted;
   VGRegimeDecision m_buy,m_sell;
   MqlRates m_rates[];
   MqlRates m_checkpoint;

   void Unknown()
     { VGRegimeUnknown(m_buy); VGRegimeUnknown(m_sell); }

   void RollDay(const datetime day)
     {
      if(day==m_day) return;
      if(m_day>0 && m_day_seen)
        {
         const int offset=m_head*VG_REGIME_SLOTS;
         for(int i=0;i<VG_REGIME_SLOTS;i++) m_history[offset+i]=m_today[i];
         m_head=(m_head+1)%VG_REGIME_SESSIONS;
         if(m_days<VG_REGIME_SESSIONS) m_days++;
        }
      m_day=day;
      m_day_seen=false;
      ArrayInitialize(m_today,EMPTY_VALUE);
     }

   int Slot(const datetime bar)
     {
      const long offset=(long)bar-(long)VGAnchor(bar,PERIOD_D1);
      if(offset<0 || offset>=86400) return -1;
      return (int)(offset/60);
     }

   int HistoricalPercentile(const int slot,double &p80)
     {
      double values[VG_REGIME_SESSIONS];
      int n=0;
      for(int row=0;row<m_days;row++)
        {
         const double value=m_history[row*VG_REGIME_SLOTS+slot];
         if(VGValidNumber(value)) values[n++]=value;
        }
      if(n<VG_REGIME_MIN_SAMPLES || !VGNearestRank80(values,n,p80)) return 0;
      return n;
     }

   void FinalizeBar()
     {
      if(m_bar<=0) return;
      RollDay(VGAnchor(m_bar,PERIOD_D1));
      m_day_seen=true;
      const bool contiguous=(m_previous_bar>0 && m_previous_bar+m_seconds==m_bar);
      if(!contiguous) m_close_count=0;
      if(m_close_count<11) m_closes[m_close_count++]=m_close;
      else
        {
         for(int i=0;i<10;i++) m_closes[i]=m_closes[i+1];
         m_closes[10]=m_close;
        }

      const datetime anchor=VGAnchor(m_bar,m_pivot);
      const bool valid=(m_weighted.anchor==anchor && anchor!=m_bad_anchor &&
                        m_weighted.weight>0.0 && m_weighted.mean!=0.0);
      double bw=EMPTY_VALUE;
      if(valid)
         bw=2.0*MathSqrt(MathMax(0.0,m_weighted.m2/m_weighted.weight))/MathAbs(m_weighted.mean);
      const bool bw_valid=valid && VGValidNumber(bw);
      const bool comparable=contiguous && m_have_bw && bw_valid && m_previous_anchor==anchor;
      if(comparable)
        {
         const double expansion=bw-m_previous_bw;
         const int slot=Slot(m_bar);
         double p80=EMPTY_VALUE,ker=0.0;
         if(slot>=0 && VGValidNumber(expansion))
           {
            const int n=HistoricalPercentile(slot,p80);
            // Current-session values never enter their own reference distribution.
            m_today[slot]=expansion;
            if(VGSignedKER(m_closes,m_close_count,ker))
              {
               VGRegimeObserve(m_buy,VG_BUY,ker,expansion,p80,n);
               VGRegimeObserve(m_sell,VG_SELL,ker,expansion,p80,n);
               m_buy.observed_bar=(m_buy.known ? m_bar : 0);
               m_sell.observed_bar=(m_sell.known ? m_bar : 0);
              }
            else Unknown();
           }
         else Unknown();
        }
      else if(!(contiguous && m_have_bw && bw_valid && m_previous_anchor!=anchor))
         Unknown();
      else
        {
         // Routine anchor reset: retain last valid state, but do not count
         // this noncomparable observation toward the two-bar thaw.
         m_buy.normal_count=0;
         m_sell.normal_count=0;
        }
      m_previous_bar=m_bar;
      m_previous_anchor=anchor;
      m_previous_bw=bw;
      m_have_bw=bw_valid;
      m_bar=0;
     }

   bool Ingest(const MqlRates &rate)
     {
      if(rate.time<=0 || (m_cursor>0 && rate.time<=m_cursor) ||
         !VGValidNumber(rate.high) || !VGValidNumber(rate.low) ||
         !VGValidNumber(rate.close) || rate.high<rate.low ||
         rate.close<rate.low || rate.close>rate.high || rate.tick_volume<0) return false;
      const datetime start=VGAnchor(rate.time,m_micro);
      if(start<=0) return false;
      if(m_bar>0 && start!=m_bar) FinalizeBar();
      m_bar=start;
      m_close=rate.close;
      const double price=(rate.high+rate.low+rate.close)/3.0;
      if(!VGAddWeighted(m_weighted,VGAnchor(rate.time,m_pivot),price,(double)rate.tick_volume))
         return false;
      m_cursor=rate.time;
      m_checkpoint=rate;
      return true;
     }

   bool SameCheckpoint(const MqlRates &r)
     {
      return r.time==m_checkpoint.time && r.high==m_checkpoint.high &&
             r.low==m_checkpoint.low && r.close==m_checkpoint.close &&
             r.tick_volume==m_checkpoint.tick_volume;
     }

   void ResetHistory()
     {
      m_loaded=false; m_day_seen=false; m_have_bw=false;
      m_head=0; m_days=0; m_close_count=0;
      m_day=0; m_cutoff=0; m_cursor=0; m_bar=0; m_previous_bar=0;
      m_previous_anchor=0; m_bad_anchor=0; m_first=0;
      m_previous_bw=0.0; m_close=0.0;
      VGResetVWAP(m_weighted,0);
      ZeroMemory(m_buy); ZeroMemory(m_sell);
      ZeroMemory(m_checkpoint);
      ArrayInitialize(m_today,EMPTY_VALUE);
      ArraySetAsSeries(m_rates,false);
     }

   bool Read(const string symbol,const datetime cutoff,const bool rebuild)
     {
      datetime start;
      if(rebuild)
        {
         ResetHistory();
         start=VGAnchor(VGAnchor(cutoff,PERIOD_D1)-110*86400,m_pivot);
         const datetime available=(datetime)SeriesInfoInteger(symbol,PERIOD_M1,SERIES_FIRSTDATE);
         if(available>start) start=available;
        }
      else start=m_cursor;
      const int copied=CopyRates(symbol,PERIOD_M1,start,cutoff-1,m_rates);
      if(copied<=0 || !SeriesInfoInteger(symbol,PERIOD_M1,SERIES_SYNCHRONIZED)) return false;
      const datetime first=(datetime)SeriesInfoInteger(symbol,PERIOD_M1,SERIES_FIRSTDATE);
      if(first<=0 || m_rates[copied-1].time>=cutoff) return false;
      if(rebuild)
        {
         const datetime a=VGAnchor(m_rates[0].time,m_pivot);
         if(m_rates[0].time>a && first>a) m_bad_anchor=a;
        }
      else if(first<m_first || !SameCheckpoint(m_rates[0])) return false;

      for(int i=(rebuild ? 0 : 1);i<copied;i++)
        if(!Ingest(m_rates[i])) return false;
      if(m_bar>0 && m_bar+m_seconds<=cutoff) FinalizeBar();
      if(m_previous_bar+m_seconds!=cutoff) Unknown();
      m_first=first; m_cutoff=cutoff; m_loaded=true;
      return true;
     }

public:
   CVGMarketRegime(void) { m_enabled=false; m_attempt=0; ResetHistory(); }

   void Init(const VGConfig &config)
     {
      m_enabled=config.regime_filter; m_micro=config.micro_tf;
      m_pivot=config.pivot_tf; m_seconds=PeriodSeconds(m_micro);
      m_attempt=0;
      ResetHistory();
     }

   void Refresh(const string symbol,const datetime now)
     {
      if(!m_enabled) return;
      const datetime cutoff=VGAnchor(now,m_micro);
      if(cutoff<=0 || m_seconds<=0) { Unknown(); return; }
      if(!SeriesInfoInteger(symbol,PERIOD_M1,SERIES_SYNCHRONIZED))
        { m_loaded=false; Unknown(); }
      if(m_loaded && cutoff==m_cutoff) return;
      if(m_attempt==now) return;
      m_attempt=now;
      if(m_loaded && cutoff>m_cutoff && Read(symbol,cutoff,false)) return;
      if(!Read(symbol,cutoff,true)) { m_loaded=false; Unknown(); }
     }

   bool Allowed(const VG_DIRECTION direction)
     {
      if(!m_enabled) return true;
      if(direction==VG_BUY) return m_buy.known && !m_buy.frozen;
      if(direction==VG_SELL) return m_sell.known && !m_sell.frozen;
      return false;
     }

   string State(const VG_DIRECTION direction)
     {
      if(!m_enabled) return "OFF";
      if(direction==VG_BUY)
         return !m_buy.known ? "WARMUP" : (m_buy.frozen ? "FREEZE" : "NORMAL");
      if(direction==VG_SELL)
         return !m_sell.known ? "WARMUP" : (m_sell.frozen ? "FREEZE" : "NORMAL");
      return "NEUTRAL";
     }

   void Snapshot(const VG_DIRECTION direction,VGRegimeDecision &out)
     {
      if(direction==VG_BUY) out=m_buy;
      else if(direction==VG_SELL) out=m_sell;
      else ZeroMemory(out);
     }
  };

#endif
