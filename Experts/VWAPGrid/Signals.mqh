#ifndef VWAP_GRID_SIGNALS_MQH
#define VWAP_GRID_SIGNALS_MQH
#include "VWAP.mqh"
#include "Pivots.mqh"

struct VGEntrySignal
  {
   VG_DIRECTION direction;
   int pivot_index;
   double pivot;
   double quote;
   double previous_quote; // Observation only; never used for admission.
   int eligible_mask,blocked_mask;
   string reason;
  };

// The public tick-decision seam owns the crossing baseline. A newly eligible
// direction or pivot must first establish a baseline, never replay an old touch.
class CVGEntrySignals
  {
private:
   bool m_has_previous;
   double m_bid,m_ask,m_limit;
   VG_DIRECTION m_direction;
   VGPivotLadder m_ladder;
public:
   CVGEntrySignals(void) { Reset(); }
   void Reset(void)
     {
      m_has_previous=false;
      m_bid=0.0;
      m_ask=0.0;
      m_limit=0.0;
      m_direction=VG_NEUTRAL;
      VGClearLadder(m_ladder);
     }

   void Evaluate(const double bid,const double ask,const VGVWAPSnapshot &macro,
                 const VGVWAPSnapshot &micro,const VGPivotLadder &ladder,
                 const VG_ENTRY_MODE mode,const double deviation,const bool allowed,
                 VGEntrySignal &out)
     {
      out.direction=VG_NEUTRAL;
      out.pivot_index=-1;
      out.pivot=EMPTY_VALUE;
      out.quote=EMPTY_VALUE; out.previous_quote=EMPTY_VALUE;
      out.eligible_mask=0; out.blocked_mask=0;
      out.reason="MARKET DATA UNAVAILABLE";
      if(!allowed || !macro.valid || !micro.valid || ladder.count<2 ||
         ladder.count>VG_LEGACY_MAX_PIVOTS || !VGValidQuote(bid,ask) ||
         !VGValidNumber(macro.value) || !VGValidNumber(micro.value) ||
         !VGValidNumber(micro.sigma) || micro.sigma<0.0 ||
         !VGValidNumber(deviation) || deviation<=0.0 ||
         (mode!=VWAP && mode!=BANDS))
        {
         if(!allowed) out.reason="ENTRY GATE CLOSED";
         Reset();
         return;
        }
      const double midpoint=bid+(ask-bid)*0.5;
      const VG_DIRECTION direction=(midpoint>macro.value ? VG_BUY :
                                    (midpoint<macro.value ? VG_SELL : VG_NEUTRAL));
      if(direction==VG_NEUTRAL)
        {
         Reset();
         out.reason="MACRO NEUTRAL";
         return;
        }
      const double limit=micro.value+(mode==BANDS ? -(double)direction*deviation*micro.sigma : 0.0);
      if(!VGValidNumber(limit)) { Reset(); return; }
      const bool comparable=m_has_previous && direction==m_direction && VGSameLadder(ladder,m_ladder);
      out.reason=(comparable ? "NO FRESH ELIGIBLE CROSSING" : "BASELINE");
      if(comparable)
        {
         // Ascending order: first downward crossing selected is the lowest
         // eligible pivot; last upward crossing selected is the highest.
         for(int i=0;i<ladder.count;i++)
           {
            const double p=ladder.prices[i];
            const bool crossed=(direction==VG_BUY ?
               p<limit && p<m_limit && m_ask>p && ask<=p :
               p>limit && p>m_limit && m_bid<p && bid>=p);
            if(!crossed) continue;
            out.direction=direction;
            out.pivot_index=i;
            out.pivot=p;
            out.quote=(direction==VG_BUY ? ask : bid);
            out.reason="ENTRY SIGNAL";
            if(direction==VG_BUY) break;
           }
        }
      m_has_previous=true;
      m_direction=direction;
      m_bid=bid;
      m_ask=ask;
      m_limit=limit;
      m_ladder=ladder;
     }
  };

#endif
