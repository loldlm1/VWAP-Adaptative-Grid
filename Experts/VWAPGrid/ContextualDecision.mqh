#ifndef VWAP_GRID_CONTEXTUAL_DECISION_MQH
#define VWAP_GRID_CONTEXTUAL_DECISION_MQH
#include "ExtendedPlanning.mqh"

// A research recommendation, never an input to order submission. The model
// must supply a conservative net-R utility and already-approved risk limits;
// this contract does not invent a probability, penalty or confidence bound.
struct VGContextualEvidence
  {
   bool replay_verified,protocol_approved,costs_known;
   long training_end_ms;
   string model;
  };
struct VGContextualScore
  {
   int mask;
   bool supported,within_limits;
   double utility;
  };
struct VGContextualDecision
  {
   string status,reason;
   int mask;
   double utility;
  };
VGContextualDecision VGContextualEvaluate(const VGResearchUniverse &universe,const VGContextualEvidence &evidence,
                                         const VGContextualScore &scores[],const long decision_ms)
  {
   VGContextualDecision result;
   result.status="NO_MODEL"; result.reason="REPLAY_PARITY_UNVERIFIED"; result.mask=0; result.utility=EMPTY_VALUE;
   if(!universe.complete) { result.reason="INCOMPLETE_SEARCH"; return result; }
   if(!evidence.replay_verified) return result;
   if(!evidence.protocol_approved || evidence.model=="" || evidence.model=="NA" || evidence.training_end_ms<=0 ||
      evidence.training_end_ms>=decision_ms)
     { result.reason="MODEL_EVIDENCE_UNAVAILABLE"; return result; }
   if(!evidence.costs_known) { result.reason="COST_UNQUALIFIED"; return result; }
   if(ArraySize(scores)!=universe.count) { result.reason="SCORE_COVERAGE"; return result; }
   int seen=0,best=0; double utility=0; bool tied=false;
   for(int i=0;i<ArraySize(scores);i++)
     {
      int index=-1;
      for(int j=0;j<universe.count;j++) if(scores[i].mask==VGPlanMask(universe.items[j].plan)) { index=j; break; }
      if(index<0 || (seen&(1<<index))!=0) { result.reason="SCORE_COVERAGE"; return result; }
      seen|=1<<index;
      if(!scores[i].supported || !scores[i].within_limits) continue;
      if(!VGValidNumber(scores[i].utility)) { result.reason="SCORE_UNAVAILABLE"; return result; }
      if(scores[i].utility>utility) { utility=scores[i].utility; best=scores[i].mask; tied=false; }
      else if(best!=0 && scores[i].utility==utility) tied=true;
     }
   result.status="ABSTAIN"; result.reason="NO_POSITIVE_SUPPORTED_UTILITY"; result.utility=0;
   if(tied) result.reason="TIED_UTILITY";
   else if(best!=0) { result.status="CANDIDATE"; result.reason="POSITIVE_SUPPORTED_UTILITY"; result.mask=best; result.utility=utility; }
   return result;
  }
#endif
