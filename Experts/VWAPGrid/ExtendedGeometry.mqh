#ifndef VWAP_GRID_EXTENDED_GEOMETRY_MQH
#define VWAP_GRID_EXTENDED_GEOMETRY_MQH
#include "VWAP.mqh"
#include "Signals.mqh"
#include "StructuralMemory.mqh"

#define VG_EXTENDED_SLOTS 17
enum VG_DEPTH_CLASS { VG_DEPTH_UNKNOWN=0, VG_NEAR=1, VG_INTERMEDIATE=2, VG_FAR=3 };
enum VG_ZONE { VG_ZONE_UNKNOWN=0, VG_SHALLOW=1, VG_MODERATE=2, VG_DEEP=3, VG_EXCLUDED=4 };

// Separate from the nine-price serialized legacy ladder. All semantic slots
// survive even when invalid or aliased to an already normalized price.
struct VGExtendedLadder
  {
   datetime period,source;
   int count;
   double tick_size,vwap,sigma;
   bool classified;
   double prices[VG_EXTENDED_SLOTS];
   int alias_mask[VG_EXTENDED_SLOTS],slot_index[VG_EXTENDED_SLOTS];
   VG_DEPTH_CLASS depth[VG_EXTENDED_SLOTS];
   VG_ZONE buy_zone[VG_EXTENDED_SLOTS],sell_zone[VG_EXTENDED_SLOTS];
  };

string VGExtendedLabel(const int slot)
  {
   if(slot<0 || slot>=VG_EXTENDED_SLOTS) return "NA";
   if(slot==8) return "C";
   return slot<8 ? "L"+IntegerToString(8-slot) : "H"+IntegerToString(slot-8);
  }

bool VGBuildExtendedLadder(const MqlRates &previous,const datetime period,
                           const double tick_size,VGExtendedLadder &out)
  {
   ZeroMemory(out);
   ArrayInitialize(out.slot_index,-1);
   const double d=previous.high-previous.low,c=previous.close;
   if(previous.time<=0 || period<=previous.time || !VGValidNumber(previous.high) ||
      !VGValidNumber(previous.low) || !VGValidNumber(c) || !VGValidNumber(d) ||
      d<=0.0 || previous.low<=0.0 || c<previous.low || c>previous.high ||
      !VGValidNumber(tick_size) || tick_size<=0.0) return false;
   double ratio[8]={1.1/12.0,1.1/6.0,1.1/4.0,1.1/2.0,0.825,1.100,1.375,1.650};
   out.tick_size=tick_size;
   for(int slot=0;slot<VG_EXTENDED_SLOTS;slot++)
     {
      double raw=c;
      if(slot<8) raw-=ratio[7-slot]*d;
      if(slot>8) raw+=ratio[slot-9]*d;
      const double units=raw/tick_size;
      if(!VGValidNumber(raw) || !VGValidNumber(units) || units<=0.0 || units>9e15) continue;
      const double price=MathRound(units)*tick_size;
      if(!VGValidNumber(price) || price<=0.0) continue;
      int i=out.count-1;
      if(i<0 || price!=out.prices[i])
        {
         if(i>=0 && price<out.prices[i]) return false;
         i=out.count++;
         out.prices[i]=price;
        }
      out.slot_index[slot]=i;
      out.alias_mask[i]|=1<<slot;
     }
   out.period=period; out.source=previous.time;
   return out.count>=2;
  }

VG_ZONE VGExtendedZone(const VG_DIRECTION direction,const double price,
                       const double vwap,const double lower,const double upper)
  {
   if(!VGValidNumber(price) || !VGValidNumber(vwap) || !VGValidNumber(lower) ||
      !VGValidNumber(upper) || lower>vwap || upper<vwap) return VG_ZONE_UNKNOWN;
   if(direction==VG_BUY)
     {
      if(price>upper) return VG_EXCLUDED;
      if(price>=vwap) return VG_SHALLOW;
      return price>=lower ? VG_MODERATE : VG_DEEP;
     }
   if(direction==VG_SELL)
     {
      if(price<lower) return VG_EXCLUDED;
      if(price<=vwap) return VG_SHALLOW;
      return price<=upper ? VG_MODERATE : VG_DEEP;
     }
   return VG_ZONE_UNKNOWN;
  }

bool VGClassifyExtended(const VGVWAPSnapshot &pivot,const datetime now,
                        const ENUM_TIMEFRAMES period,const double deviation,VGExtendedLadder &ladder)
  {
   ladder.classified=false;
   ladder.vwap=EMPTY_VALUE; ladder.sigma=EMPTY_VALUE;
   for(int i=0;i<VG_EXTENDED_SLOTS;i++)
     { ladder.depth[i]=VG_DEPTH_UNKNOWN; ladder.buy_zone[i]=VG_ZONE_UNKNOWN; ladder.sell_zone[i]=VG_ZONE_UNKNOWN; }
   if(ladder.count<2 || ladder.count>VG_EXTENDED_SLOTS || ladder.period!=pivot.anchor ||
      !VGVolatilityReady(pivot,now,period,ladder.tick_size) || !VGValidNumber(pivot.value) ||
      !VGValidNumber(deviation) || deviation<=0.0) return false;
   const double upper=pivot.value+deviation*pivot.sigma,lower=pivot.value-deviation*pivot.sigma;
   if(!VGValidNumber(upper) || !VGValidNumber(lower)) return false;
   int ranks[VG_EXTENDED_SLOTS];
   double distances[VG_EXTENDED_SLOTS];
   for(int i=0;i<ladder.count;i++)
     {
      if(!VGValidNumber(ladder.prices[i]) || ladder.prices[i]<=0.0 ||
         (i>0 && ladder.prices[i]<=ladder.prices[i-1])) return false;
      distances[i]=MathAbs(ladder.prices[i]-pivot.value);
      if(!VGValidNumber(distances[i])) return false;
      ranks[i]=i;
      for(int j=i;j>0 && distances[ranks[j]]<distances[ranks[j-1]];j--)
        { const int tmp=ranks[j]; ranks[j]=ranks[j-1]; ranks[j-1]=tmp; }
     }
   const int q=ladder.count/3,rem=ladder.count%3;
   const int near_end=q+(rem>0 ? 1 : 0),mid_end=near_end+q+(rem>1 ? 1 : 0);
   int first=0;
   while(first<ladder.count)
     {
      int end=first+1;
      const double anchor=distances[ranks[first]];
      while(end<ladder.count && distances[ranks[end]]-anchor<=ladder.tick_size*0.5) end++;
      const VG_DEPTH_CLASS depth=first<near_end ? VG_NEAR : (first<mid_end ? VG_INTERMEDIATE : VG_FAR);
      for(int j=first;j<end;j++) ladder.depth[ranks[j]]=depth;
      first=end;
     }
   for(int i=0;i<ladder.count;i++)
     {
      ladder.buy_zone[i]=VGExtendedZone(VG_BUY,ladder.prices[i],pivot.value,lower,upper);
      ladder.sell_zone[i]=VGExtendedZone(VG_SELL,ladder.prices[i],pivot.value,lower,upper);
     }
   ladder.vwap=pivot.value; ladder.sigma=pivot.sigma; ladder.classified=true;
   return true;
  }

int VGExtendedEligibleMask(const VGExtendedLadder &ladder,const VG_DIRECTION dir)
  {
   if(!ladder.classified || (dir!=VG_BUY && dir!=VG_SELL) || ladder.count<2 || ladder.count>VG_EXTENDED_SLOTS) return 0;
   int mask=0;
   for(int i=0;i<ladder.count;i++)
     {
      const VG_ZONE zone=dir==VG_BUY ? ladder.buy_zone[i] : ladder.sell_zone[i];
      if(zone==VG_SHALLOW || zone==VG_MODERATE || zone==VG_DEEP) mask|=1<<i;
     }
   return mask;
  }

bool VGAdverseCross(const VG_DIRECTION dir,const double previous,const double current,const double price)
  {
   if(!VGValidNumber(previous) || !VGValidNumber(current) || !VGValidNumber(price) ||
      previous<=0.0 || current<=0.0 || price<=0.0) return false;
   return dir==VG_BUY ? previous>price && current<=price :
          (dir==VG_SELL && previous<price && current>=price);
  }

// Macro relation is evaluated against the frozen basket direction. A valid
// opposite relation is not an invalid or neutral observation.
enum VG_MACRO_RELATION { VG_MACRO_INVALID=0, VG_MACRO_NEUTRAL=1, VG_MACRO_ALIGNED=2, VG_MACRO_OPPOSITE=3 };
VG_MACRO_RELATION VGMacroRelation(const VG_DIRECTION direction,const double bid,const double ask,const VGVWAPSnapshot &macro)
  {
   if((direction!=VG_BUY && direction!=VG_SELL) || !macro.valid || !VGValidNumber(macro.value) ||
      !VGValidQuote(bid,ask) || bid<=0.0 || ask<=0.0) return VG_MACRO_INVALID;
   const double mid=bid+(ask-bid)*0.5;
   if(!VGValidNumber(mid)) return VG_MACRO_INVALID;
   if(mid==macro.value) return VG_MACRO_NEUTRAL;
   return (direction==VG_BUY ? mid>macro.value : mid<macro.value) ? VG_MACRO_ALIGNED : VG_MACRO_OPPOSITE;
  }
bool VGAdaptiveAdditionPermission(const VG_MACRO_RELATION relation,const bool allowed)
  { return allowed && (relation==VG_MACRO_ALIGNED || relation==VG_MACRO_OPPOSITE); }

// Closed-data decisions cannot be carried across an unprocessed new M1 bar.
// A changed executable quote also requires a fresh crossing as before.
bool VGAdditionQuoteCurrent(const MqlTick &decision,const MqlTick &fresh)
  {
   return decision.time>0 && fresh.time>=decision.time && decision.time_msc>0 &&
          fresh.time_msc>=decision.time_msc && VGValidQuote(fresh.bid,fresh.ask) && fresh.bid>0.0 && fresh.ask>0.0 &&
          fresh.bid==decision.bid && fresh.ask==decision.ask &&
          VGAnchor(fresh.time,PERIOD_M1)==VGAnchor(decision.time,PERIOD_M1);
  }

// Returns the deepest crossed eligible reference; no synthetic/backfill order.
class CVGExtendedSignals
  {
private:
   bool m_ready;
   double m_previous;
   VG_DIRECTION m_direction;
   int m_mask;
   VGExtendedLadder m_ladder;
public:
   CVGExtendedSignals(void) { Reset(); }
   void Reset(void) { m_ready=false; m_previous=0.0; m_direction=VG_NEUTRAL; m_mask=0; ZeroMemory(m_ladder); }
   void Evaluate(const double bid,const double ask,const VGVWAPSnapshot &macro,
                 const VGExtendedLadder &ladder,const bool allowed,VGEntrySignal &out,const int blocked_mask=0)
     {
      out.direction=VG_NEUTRAL; out.pivot_index=-1; out.pivot=EMPTY_VALUE;
      out.quote=EMPTY_VALUE; out.previous_quote=EMPTY_VALUE;
      out.eligible_mask=0; out.blocked_mask=0; out.reason="ENTRY GATE CLOSED";
      if(!allowed || !macro.valid || !VGValidNumber(macro.value) || !VGValidQuote(bid,ask) ||
         bid<=0.0 || ask<=0.0 || !ladder.classified) { Reset(); return; }
      const double midpoint=bid+(ask-bid)*0.5;
      const VG_DIRECTION dir=midpoint>macro.value ? VG_BUY : (midpoint<macro.value ? VG_SELL : VG_NEUTRAL);
      const int eligible=VGExtendedEligibleMask(ladder,dir);
      const int mask=eligible&~blocked_mask;
      if(mask==0) { if(eligible!=0) out.reason="STRUCTURAL MEMORY: ENTRY BLOCKED"; Reset(); return; }
      const double quote=dir==VG_BUY ? ask : bid;
      bool same=m_ready && m_direction==dir && m_mask==mask && m_ladder.period==ladder.period &&
                m_ladder.source==ladder.source && m_ladder.count==ladder.count;
      if(same) for(int i=0;i<ladder.count;i++)
         if(m_ladder.prices[i]!=ladder.prices[i] || m_ladder.alias_mask[i]!=ladder.alias_mask[i]) { same=false; break; }
      if(same)
        {
         int chosen=-1;
         for(int i=0;i<ladder.count;i++)
            if((mask&(1<<i))!=0 && VGAdverseCross(dir,m_previous,quote,ladder.prices[i]))
              { chosen=i; if(dir==VG_BUY) break; }
         if(chosen>=0)
           {
            out.direction=dir; out.pivot_index=chosen; out.pivot=ladder.prices[chosen]; out.quote=quote;
            out.previous_quote=m_previous; out.eligible_mask=eligible; out.blocked_mask=blocked_mask;
            out.reason="FRESH CROSS";
           }
         else
           {
            out.reason="NO FRESH CROSS";
            for(int i=0;i<ladder.count;i++) if((eligible&blocked_mask&(1<<i))!=0 && VGAdverseCross(dir,m_previous,quote,ladder.prices[i]))
              { out.reason="STRUCTURAL MEMORY: CROSS BLOCKED"; break; }
           }
        }
      else out.reason="CROSSING BASELINE RESET";
      m_ready=true; m_previous=quote; m_direction=dir; m_mask=mask; m_ladder=ladder;
     }
  };
#endif
