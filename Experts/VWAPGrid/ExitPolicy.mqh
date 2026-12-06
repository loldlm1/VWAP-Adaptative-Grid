#ifndef VWAP_GRID_EXIT_POLICY_MQH
#define VWAP_GRID_EXIT_POLICY_MQH
#include "BasketState.mqh"

struct VGProfitBasis
  {
   long mode;
   double contract_size;
   double tick_size,volume_min,volume_max,volume_step;
   string account_currency,profit_currency;
  };

// Read-only projection boundary. Production and Shadow use the same native
// monetary valuation; deterministic test vectors can supply a known curve.
class CVGExitProjection
  {
protected:
   virtual bool GrossProfit(const VGExposure &leg,const double price,double &gross)
     { return VGProjectedProfit(symbol,direction,leg.volume,leg.price,price,gross); }

public:
   string symbol;
   VG_DIRECTION direction;
   double ledger,cost;
   int count;
   VGExposure legs[VG_MAX_MEMBERS];

   virtual bool ProfitBasis(VGProfitBasis &basis)
     {
      ZeroMemory(basis);
      // Keep optimization conservative, including its optional profit-in-pips
      // valuation. No alternate monetary formula replaces OrderCalcProfit.
      if(MQLInfoInteger(MQL_OPTIMIZATION)) return false;
      basis.account_currency=AccountInfoString(ACCOUNT_CURRENCY);
      return SymbolInfoInteger(symbol,SYMBOL_TRADE_CALC_MODE,basis.mode) &&
             SymbolInfoDouble(symbol,SYMBOL_TRADE_CONTRACT_SIZE,basis.contract_size) &&
             SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE,basis.tick_size) &&
             SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN,basis.volume_min) &&
             SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX,basis.volume_max) &&
             SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP,basis.volume_step) &&
             SymbolInfoString(symbol,SYMBOL_CURRENCY_PROFIT,basis.profit_currency);
     }

   virtual bool Net(const double price,double &net)
     {
      net=ledger;
      if(count<1 || count>VG_MAX_MEMBERS || !VGValidNumber(ledger) ||
         !VGValidNumber(cost) || cost<0.0 || !VGValidNumber(price)) return false;
      for(int i=0;i<count;i++)
        {
         double gross;
         if(!VGValidNumber(legs[i].swap) || !GrossProfit(legs[i],price,gross))
            return false;
         net+=gross+legs[i].swap-legs[i].volume*cost;
        }
      return VGValidNumber(net);
     }
  };

struct VGProtectionView
  {
   double peak,desired,group_net,broker_net,shortfall;
   int confirmed,members;
   double server_stops[VG_MAX_MEMBERS];
  };

double VGProtectionShortfall(const double desired,const double committed)
  {
   if(!VGValidNumber(desired) || !VGValidNumber(committed)) return EMPTY_VALUE;
   return MathMax(0.0,desired-committed);
  }

// Per-member server stops are not a simultaneous basket execution.
void VGProtectionSnapshot(CVGExitProjection &p,const bool costs_known,const bool active,
                          const double peak,const double percent,const double group_stop,
                          const double tolerance,VGProtectionView &out)
  {
   ZeroMemory(out);
   out.peak=(active ? peak : EMPTY_VALUE);
   out.desired=(active ? peak*(percent/100.0) : EMPTY_VALUE);
   out.group_net=EMPTY_VALUE; out.broker_net=EMPTY_VALUE; out.shortfall=EMPTY_VALUE;
   out.members=p.count;
   if(p.count<1 || p.count>VG_MAX_MEMBERS) return;
   bool valid=costs_known && VGValidNumber(p.ledger) && VGValidNumber(p.cost) && p.cost>=0.0;
   double total=p.ledger;
   for(int i=0;i<p.count;i++)
     {
      const double sl=p.legs[i].stop;
      out.server_stops[i]=(sl!=0.0 && VGValidNumber(sl) ? sl : EMPTY_VALUE);
      if(group_stop!=0.0 && VGValidNumber(sl) && sl!=0.0 &&
         (double)p.direction*(sl-group_stop)>=-tolerance) out.confirmed++;
      if(!valid) continue;
      double gross;
      if(sl==0.0 || !VGValidNumber(sl) || !VGValidNumber(p.legs[i].swap) ||
         !VGProjectedProfit(p.symbol,p.direction,p.legs[i].volume,p.legs[i].price,sl,gross))
         { valid=false; continue; }
      total+=gross+p.legs[i].swap-p.legs[i].volume*p.cost;
     }
   if(valid && VGValidNumber(total)) out.broker_net=total;
   if(costs_known && group_stop!=0.0)
     {
      double net;
      if(p.Net(group_stop,net)) out.group_net=net;
     }
   out.shortfall=VGProtectionShortfall(out.desired,out.group_net);
  }

struct VGExitMarket
  {
   double quote,tick_size,stops,freeze;
   long time_ms;
  };

struct VGExitState
  {
   bool active;
   long reached;
   double peak,stop;
   long activation_ms;
   VG_ACTIVATION_ROUTE route;
  };

struct VGExitDecision
  {
   bool fallback,attempt,changed,advanced,activated;
   double target,current_net,desired,monetary,structural;
   VGExitState next;
  };

bool VGExitStopValid(const VG_DIRECTION dir,const VGExitMarket &m,const double p)
  {
   if((dir!=VG_BUY && dir!=VG_SELL) || !VGValidNumber(p) || p==0.0 ||
      !VGValidNumber(m.quote) || !VGValidNumber(m.tick_size) || m.tick_size<=0.0 ||
      !VGValidNumber(m.stops) || !VGValidNumber(m.freeze) || m.stops<0.0 || m.freeze<0.0)
      return false;
   const double distance=(double)dir*(m.quote-p);
   const double units=p/m.tick_size;
   return VGValidNumber(units) && MathAbs(units)<=9e15 &&
          MathAbs(p-MathRound(units)*m.tick_size)<=m.tick_size*1e-7 &&
          distance>=m.tick_size*0.999999 && distance+m.tick_size*1e-8>=m.stops &&
          (m.freeze<=0.0 || distance>m.freeze);
  }

// Same fixed-target selection as the original basket policy.
bool VGExitTarget(CVGExitProjection &projection,const VGPlan &plan,const int deepest,double &target)
  {
   target=EMPTY_VALUE;
   const int start=VGLevelIndex(plan,deepest);
   const int dir=(int)plan.direction;
   if(start<0 || (dir!=1 && dir!=-1)) return false;
   for(int i=start+dir;i>=0 && i<plan.ladder.count;i+=dir)
     {
      double net;
      if(!projection.Net(plan.ladder.prices[i],net)) return false;
      if(net>0.0) { target=plan.ladder.prices[i]; return true; }
     }
   return false;
  }

// Favorable integer coordinates: higher is always more protective. Full
// initial activation never accepts a below-target stop. Active baskets may
// take the best feasible partial improvement, retaining the existing stop.
bool VGExitMoneyStop(CVGExitProjection &projection,const VG_DIRECTION dir,
                     const VGExitMarket &m,const double boundary,const VGExitState &state,
                     const double floor_money,const bool allow_partial,double &price)
  {
   price=EMPTY_VALUE;
   const double size=m.tick_size;
   if((dir!=VG_BUY && dir!=VG_SELL) || !VGValidNumber(size) || size<=0.0 ||
      !VGValidNumber(floor_money) || floor_money<0.0 || !VGValidNumber(boundary) ||
      !VGValidNumber(m.quote) || !VGValidNumber(m.stops) || !VGValidNumber(m.freeze) ||
      m.stops<0.0 || m.freeze<0.0) return false;
   double lo=MathCeil((double)dir*boundary/size);
   const double distance=MathMax(size,MathMax(m.stops,m.freeze));
   double hi=MathFloor(((double)dir*m.quote-distance)/size);
   if(!VGValidNumber(lo) || !VGValidNumber(hi) || MathAbs(lo)>9e15 || MathAbs(hi)>9e15) return false;
   if(state.active)
     {
      double previous;
      if(!projection.Net(state.stop,previous)) return false;
      // Reproject existing protection; a target already satisfied cannot
      // justify tightening the monetary component by another tick.
      if(previous>=floor_money) return false;
      lo=MathMax(lo,MathRound((double)dir*state.stop/size)+1.0);
     }
   // Check the next tick too: division of an exact boundary price can
   // round infinitesimally below an integer. The actual stop test decides.
   if(hi<9e15 && VGExitStopValid(dir,m,(double)dir*(hi+1.0)*size)) hi+=1.0;
   // Freeze distance is strict. Account for a boundary tick and rounding.
   for(int i=0;i<3 && hi>=lo && !VGExitStopValid(dir,m,(double)dir*hi*size);i++) hi-=1.0;
   if(hi<lo || !VGExitStopValid(dir,m,(double)dir*hi*size)) return false;
   // An unchanged peak can still become feasible as quote constraints relax.
   // If no tick beyond the committed stop is available, no solve is needed.
   double low_net,high_net;
   if(!projection.Net((double)dir*lo*size,low_net) ||
      !projection.Net((double)dir*hi*size,high_net) || low_net>high_net) return false;
   if(high_net<floor_money)
     {
      if(!allow_partial || high_net<0.0) return false;
      price=(double)dir*hi*size;
      return VGTrailImproves(dir,state.active,state.stop,price);
     }
   if(low_net<floor_money)
     {
      for(int i=0;i<64 && hi-lo>1.0;i++)
        {
         const double mid=MathFloor(lo+(hi-lo)*0.5);
         double net;
         if(!projection.Net((double)dir*mid*size,net) || net<low_net || net>high_net) return false;
         if(net>=floor_money) { hi=mid; high_net=net; }
         else { lo=mid; low_net=net; }
        }
      if(hi-lo>1.0) return false;
     }
   else hi=lo;
   price=(double)dir*hi*size;
   double actual;
   if(!VGExitStopValid(dir,m,price) || !projection.Net(price,actual) || actual<floor_money ||
      !VGTrailImproves(dir,state.active,state.stop,price)) { price=EMPTY_VALUE; return false; }
   return true;
  }

// The decision is pure with respect to order submission, persistence, and
// research. The caller enforces existing stop/emergency priority first.
void VGAdaptiveExit(CVGExitProjection &projection,const VGPlan &plan,
                    const int deepest,const int executed,const int fixed_max,const int trailing_offset,
                    const bool costs_known,const double percent,const VGExitMarket &m,
                    const VGExitState &prior,VGExitDecision &out)
  {
   ZeroMemory(out);
   out.next=prior;
   out.target=EMPTY_VALUE; out.current_net=EMPTY_VALUE; out.desired=EMPTY_VALUE;
   out.monetary=EMPTY_VALUE; out.structural=EMPTY_VALUE;
   if(deepest<1 || deepest>plan.depth || executed<1 || trailing_offset<1 ||
      !VGValidNumber(percent) || percent<=0.0 || percent>=100.0 ||
      !VGValidNumber(m.tick_size) || m.tick_size<=0.0) return;
   const VG_DIRECTION dir=plan.direction;
   const bool current_valid=projection.Net(m.quote,out.current_net);
   if(!current_valid) out.current_net=EMPTY_VALUE;
   bool target_hit=false;
   if(!prior.active && VGExitTarget(projection,plan,deepest,out.target))
      target_hit=(dir==VG_BUY ? m.quote>=out.target : m.quote<=out.target);
   out.attempt=target_hit;
   // Only deep baskets may arm structurally. Once protection has armed,
   // real structural references can complement money at any depth.
   bool structural_ok=false;
   if(prior.active || executed>fixed_max)
     {
      long reached=VGTrailReached(plan,deepest,m.quote);
      const int entry=VGLevelIndex(plan,deepest);
      const int favorable=(dir==VG_BUY ? plan.ladder.count-1-entry : entry);
      if(favorable<2 && reached>=plan.ladder.count) reached=plan.ladder.count-1;
      if(reached>out.next.reached) { out.next.reached=reached; out.changed=true; }
      const long index=out.next.reached-(long)trailing_offset;
      double candidate,net;
      if(index>=0 && (favorable>=2 || index<plan.ladder.count) &&
         VGTrailReference(plan,index,candidate))
        {
         candidate=MathRound(candidate/m.tick_size)*m.tick_size;
         if((double)dir*(candidate-VGInvalidation(plan))>=0.0 &&
            VGTrailImproves(dir,prior.active,prior.stop,candidate) &&
            costs_known && current_valid && VGExitStopValid(dir,m,candidate) &&
            projection.Net(candidate,net) && net>=0.0)
           { out.structural=candidate; structural_ok=true; }
        }
     }
   if(!costs_known)
     {
      if(!prior.active && executed<=fixed_max && target_hit && current_valid && out.current_net>0.0)
         out.fallback=true;
      return;
     }
   if(!current_valid) return;
   if(!prior.active && !target_hit && !structural_ok) return;
   out.attempt=out.attempt || (!prior.active && structural_ok);
   const double peak=prior.active ? MathMax(prior.peak,out.current_net) : out.current_net;
   if(!VGValidNumber(peak) || peak<0.0) return;
   out.desired=peak*(percent/100.0);
   bool money_ok=false;
   if(prior.active || (target_hit && out.current_net>0.0))
      money_ok=VGExitMoneyStop(projection,dir,m,VGInvalidation(plan),prior,
                               out.desired,prior.active,out.monetary);
   if(prior.active && peak>prior.peak) { out.next.peak=peak; out.changed=true; }
   if(!money_ok && !structural_ok)
     {
      if(!prior.active && target_hit && out.current_net>0.0) out.fallback=true;
      return;
     }
   const bool money_wins=money_ok && (!structural_ok || (double)dir*(out.monetary-out.structural)>0.0);
   out.next.stop=money_wins ? out.monetary : out.structural;
   out.next.peak=peak; out.next.active=true;
   out.advanced=true; out.changed=true;
   if(!prior.active)
     {
      out.activated=true;
      out.next.activation_ms=m.time_ms;
      out.next.route=money_wins ? VG_ACT_MONEY : VG_ACT_STRUCTURE;
     }
  }


// Distinguish an exhausted real ladder from a failed valuation.
enum VG_TARGET_STATUS { VG_TARGET_UNAVAILABLE=0, VG_TARGET_NONE=1, VG_TARGET_READY=2 };
VG_TARGET_STATUS VGExitTarget17(CVGExitProjection &projection,const VGPlan &plan,const int deepest,double &target)
  {
   target=EMPTY_VALUE;
   const int origin=VGLevelIndex(plan,deepest),dir=(int)plan.direction;
   if(origin<0 || origin>=plan.ladder.count || plan.ladder.count<2 || plan.ladder.count>VG_MAX_PIVOTS || (dir!=1 && dir!=-1))
      return VG_TARGET_UNAVAILABLE;
   for(int i=origin+dir;i>=0 && i<plan.ladder.count;i+=dir)
     {
      double net;
      if(!projection.Net(plan.ladder.prices[i],net) || !VGValidNumber(net)) return VG_TARGET_UNAVAILABLE;
      if(net>0.0) { target=plan.ladder.prices[i]; return VG_TARGET_READY; }
     }
   return VG_TARGET_NONE;
  }

class CVGActivationTarget17
  {
private:
   long m_identity;
   int m_deepest;
   double m_ledger,m_cost,m_price;
   VG_TARGET_STATUS m_status;
   bool m_reusable;
   VGProfitBasis m_basis;
   VGPlan m_plan;
   string m_symbol;
   VG_DIRECTION m_direction;
   VG_COST_QUALITY m_quality;
   int m_count;
   VGExposure m_legs[VG_MAX_MEMBERS];

   bool StableBasis(const VGProfitBasis &b)
     {
      // These documented calculation modes depend only on entry/exit prices,
      // volume and contract size in profit currency. Exact currency equality
      // removes the otherwise floating account-currency conversion.
      // https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants#enum_symbol_calc_mode
      return (b.mode==SYMBOL_CALC_MODE_FOREX || b.mode==SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE ||
              b.mode==SYMBOL_CALC_MODE_CFD || b.mode==SYMBOL_CALC_MODE_CFDLEVERAGE) &&
             b.account_currency!="" && b.account_currency==b.profit_currency &&
             VGValidNumber(b.contract_size) && b.contract_size>0.0 &&
             VGValidNumber(b.tick_size) && b.tick_size>0.0 &&
             VGValidNumber(b.volume_min) && b.volume_min>0.0 &&
             VGValidNumber(b.volume_max) && b.volume_max>=b.volume_min &&
             VGValidNumber(b.volume_step) && b.volume_step>0.0;
     }

   bool SameInputs(CVGExitProjection &p,const VGProfitBasis &b,const VGPlan &plan,
                   const int deepest,const VG_COST_QUALITY quality,const long identity)
     {
      if(!m_reusable || m_identity!=identity || m_deepest!=deepest || m_quality!=quality ||
         m_symbol!=p.symbol || m_direction!=p.direction || m_ledger!=p.ledger || m_cost!=p.cost ||
         m_count!=p.count || m_basis.mode!=b.mode || m_basis.contract_size!=b.contract_size ||
         m_basis.tick_size!=b.tick_size || m_basis.volume_min!=b.volume_min ||
         m_basis.volume_max!=b.volume_max || m_basis.volume_step!=b.volume_step ||
         m_basis.account_currency!=b.account_currency || m_basis.profit_currency!=b.profit_currency ||
         m_plan.direction!=plan.direction || m_plan.start!=plan.start || m_plan.depth!=plan.depth ||
         m_plan.selected_mask!=plan.selected_mask || m_plan.invalidation_index!=plan.invalidation_index ||
         m_plan.ladder.count!=plan.ladder.count || m_plan.ladder.period!=plan.ladder.period ||
         m_plan.ladder.source!=plan.ladder.source) return false;
      for(int i=0;i<plan.ladder.count;i++)
         if(m_plan.ladder.prices[i]!=plan.ladder.prices[i]) return false;
      for(int i=0;i<p.count;i++)
         if(m_legs[i].ticket!=p.legs[i].ticket || m_legs[i].identifier!=p.legs[i].identifier ||
            m_legs[i].volume!=p.legs[i].volume || m_legs[i].price!=p.legs[i].price ||
            m_legs[i].swap!=p.legs[i].swap) return false;
      // Floating profit and broker stops are not inputs to reference Net().
      return true;
     }

public:
   void Reset()
     { m_identity=0; m_status=VG_TARGET_UNAVAILABLE; m_price=EMPTY_VALUE; m_reusable=false; }

   VG_TARGET_STATUS Status() { return m_status; }
   double Price() { return m_price; }

   bool ReadyForView(const long identity,const int deepest,const double ledger,const double cost)
     {
      return m_identity==identity && m_status==VG_TARGET_READY && m_deepest==deepest &&
             m_ledger==ledger && m_cost==cost;
     }

   void Refresh(CVGExitProjection &projection,const VGPlan &plan,const int deepest,
                const VG_COST_QUALITY quality,const long identity)
     {
      if(quality==VG_COST_UNAVAILABLE) { Reset(); return; }
      VGProfitBasis basis;
      const bool stable=projection.count>=1 && projection.count<=VG_MAX_MEMBERS &&
                        projection.symbol!="" && projection.ProfitBasis(basis) && StableBasis(basis);
      if(stable && SameInputs(projection,basis,plan,deepest,quality,identity)) return;
      m_reusable=false;
      m_identity=identity; m_deepest=deepest;
      m_ledger=projection.ledger; m_cost=projection.cost;
      m_status=VGExitTarget17(projection,plan,deepest,m_price);
      // Never retain a failed projection. Unsupported or converted valuations
      // use the exact current native calculation on every refresh.
      if(!stable || m_status==VG_TARGET_UNAVAILABLE) return;
      m_basis=basis; m_plan=plan; m_symbol=projection.symbol; m_direction=projection.direction;
      m_quality=quality; m_count=projection.count;
      for(int i=0;i<m_count;i++) m_legs[i]=projection.legs[i];
      m_reusable=true;
     }
  };

// ADAPTIVE_17 uses only real favorable references and the full modeled
// monetary floor. The caller supplies the target from the current valuation.
void VGAdaptiveExit17AtTarget(CVGExitProjection &projection,const VGPlan &plan,const int deepest,
                              const VG_COST_QUALITY quality,const double percent,const VGExitMarket &m,
                              const VGExitState &prior,const VG_TARGET_STATUS target_status,
                              const double target,VGExitDecision &out)
  {
   ZeroMemory(out); out.next=prior;
   out.target=EMPTY_VALUE; out.current_net=EMPTY_VALUE; out.desired=EMPTY_VALUE;
   out.monetary=EMPTY_VALUE; out.structural=EMPTY_VALUE;
   const VG_DIRECTION dir=plan.direction;
   const int origin=VGLevelIndex(plan,deepest),n=plan.ladder.count;
   if(quality==VG_COST_UNAVAILABLE || (dir!=VG_BUY && dir!=VG_SELL) ||
      origin<0 || origin>=n || n<2 || n>VG_MAX_PIVOTS || plan.invalidation_index<0 || plan.invalidation_index>=n ||
      !VGValidNumber(percent) || percent<=0.0 || percent>=100.0 ||
      !VGValidNumber(m.tick_size) || m.tick_size<=0.0 ||
      !projection.Net(m.quote,out.current_net) || !VGValidNumber(out.current_net)) return;
   if(target_status==VG_TARGET_UNAVAILABLE) return;
   if(target_status==VG_TARGET_READY) out.target=target;
   const bool target_hit=target_status==VG_TARGET_READY && VGValidNumber(target) &&
                         (double)dir*(m.quote-target)>=0.0 && out.current_net>0.0;
   if(!prior.active && !target_hit) return;
   out.attempt=!prior.active && target_hit;
   if(quality==VG_COST_PROVISIONAL)
     { out.fallback=!prior.active && target_hit; return; }
   if(quality!=VG_COST_KNOWN) return;
   const double peak=prior.active ? MathMax(prior.peak,out.current_net) : out.current_net;
   if(!VGValidNumber(peak) || peak<0.0) return;
   out.desired=peak*percent/100.0;
   if(prior.active && peak>prior.peak) { out.next.peak=peak; out.changed=true; }
   // Track only actual ladder references, never the legacy synthetic extension.
   const int oriented_origin=dir==VG_BUY ? origin : n-1-origin;
   long reached=-1;
   for(int j=oriented_origin+1;j<n;j++)
     {
      double price;
      if(!VGTrailReference(plan,j,price)) return;
      if((double)dir*(m.quote-price)<0.0) break;
      reached=j;
     }
   if(reached>out.next.reached) { out.next.reached=reached; out.changed=true; }
   bool structure=false;
   const long previous=out.next.reached-1;
   double candidate,net;
   if(previous>oriented_origin && previous<n && VGTrailReference(plan,previous,candidate) &&
      (double)dir*(candidate-VGInvalidation(plan))>0.0 &&
      VGTrailImproves(dir,prior.active,prior.stop,candidate) && VGExitStopValid(dir,m,candidate) &&
      projection.Net(candidate,net) && VGValidNumber(net) && net>0.0)
     { out.structural=candidate; structure=true; }
   const bool money=VGExitMoneyStop(projection,dir,m,VGInvalidation(plan),prior,out.desired,false,out.monetary);
   if(!money && !structure)
     { if(!prior.active && target_hit) out.fallback=true; return; }
   const bool money_wins=money && (!structure || (double)dir*(out.monetary-out.structural)>0.0);
   out.next.stop=money_wins ? out.monetary : out.structural;
   out.next.peak=peak; out.next.active=true;
   out.advanced=true; out.changed=true;
   if(!prior.active)
     { out.activated=true; out.next.activation_ms=m.time_ms; out.next.route=money_wins ? VG_ACT_MONEY : VG_ACT_STRUCTURE; }
  }

// Public deterministic seam: compute target from the supplied projection.
void VGAdaptiveExit17(CVGExitProjection &projection,const VGPlan &plan,const int deepest,
                      const VG_COST_QUALITY quality,const double percent,const VGExitMarket &m,
                      const VGExitState &prior,VGExitDecision &out)
  {
   double target=EMPTY_VALUE;
   const VG_TARGET_STATUS status=(quality==VG_COST_UNAVAILABLE ? VG_TARGET_UNAVAILABLE : VGExitTarget17(projection,plan,deepest,target));
   VGAdaptiveExit17AtTarget(projection,plan,deepest,quality,percent,m,prior,status,target,out);
  }

#endif
