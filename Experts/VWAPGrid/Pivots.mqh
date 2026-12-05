#ifndef VWAP_GRID_PIVOTS_MQH
#define VWAP_GRID_PIVOTS_MQH
#include "State.mqh"

#define VG_LEGACY_MAX_PIVOTS 9
#define VG_MAX_PIVOTS 17
struct VGLegacyPivotLadder
  {
   datetime period;
   datetime source;
   int count;
   double prices[VG_LEGACY_MAX_PIVOTS];
  };

struct VGPivotLadder
  {
   datetime period;
   datetime source;
   int count;
   double prices[VG_MAX_PIVOTS];
  };

void VGClearLadder(VGPivotLadder &out)
  {
   out.period=0;
   out.source=0;
   out.count=0;
   ArrayInitialize(out.prices,0.0);
  }

bool VGInsertPivot(VGPivotLadder &out,const double price,const double tick_size)
  {
   if(!VGValidNumber(price) || !VGValidNumber(tick_size) || tick_size<=0.0) return false;
   const double ticks=MathRound(price/tick_size);
   const double normalized=ticks*tick_size;
   if(!VGValidNumber(normalized)) return false;
   int at=0;
   while(at<out.count && out.prices[at]<normalized)
     {
      if(MathAbs(out.prices[at]-normalized)<tick_size*0.5) return true;
      at++;
     }
   if(at<out.count && MathAbs(out.prices[at]-normalized)<tick_size*0.5) return true;
   if(out.count>=VG_LEGACY_MAX_PIVOTS) return false;
   for(int i=out.count;i>at;i--) out.prices[i]=out.prices[i-1];
   out.prices[at]=normalized;
   out.count++;
   return true;
  }

bool VGBuildLadder(const MqlRates &previous,const datetime period,
                   const VG_PIVOT_TYPE type,const double tick_size,VGPivotLadder &out)
  {
   VGClearLadder(out);
   const double h=previous.high,l=previous.low,c=previous.close,d=h-l;
   if(previous.time<=0 || period<=previous.time || !VGValidNumber(h) ||
      !VGValidNumber(l) || !VGValidNumber(c) || !VGValidNumber(d) ||
      d<=0.0 || c<l || c>h || !VGValidNumber(tick_size) || tick_size<=0.0) return false;
   const double p=(h+l+c)/3.0;
   if(type==Classic)
     {
      if(!VGInsertPivot(out,p,tick_size) || !VGInsertPivot(out,2*p-l,tick_size) ||
         !VGInsertPivot(out,2*p-h,tick_size) || !VGInsertPivot(out,p+d,tick_size) ||
         !VGInsertPivot(out,p-d,tick_size) || !VGInsertPivot(out,p+2*d,tick_size) ||
         !VGInsertPivot(out,p-2*d,tick_size)) return false;
     }
   else if(type==Fibonacci || type==Camarilla)
     {
      const double center=(type==Camarilla ? c : p);
      double ratios[4];
      int n=3;
      if(type==Camarilla)
        {
         n=4;
         ratios[0]=1.1/12.0;
         ratios[1]=1.1/6.0;
         ratios[2]=1.1/4.0;
         ratios[3]=1.1/2.0;
        }
      else
        {
         ratios[0]=0.382;
         ratios[1]=0.618;
         ratios[2]=1.0;
        }
      if(!VGInsertPivot(out,center,tick_size)) return false;
      for(int i=0;i<n;i++)
         if(!VGInsertPivot(out,center-ratios[i]*d,tick_size) ||
            !VGInsertPivot(out,center+ratios[i]*d,tick_size)) return false;
     }
   else return false;
   if(out.count<2) return false;
   out.period=period;
   out.source=previous.time;
   return true;
  }

bool VGSameLadder(const VGPivotLadder &a,const VGPivotLadder &b)
  {
   if(a.period!=b.period || a.source!=b.source || a.count!=b.count) return false;
   for(int i=0;i<a.count;i++) if(a.prices[i]!=b.prices[i]) return false;
   return true;
  }

#endif
