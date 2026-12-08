#property version "1.060"
#property description "Cumulative native deterministic scenarios; never sends orders"
#include "VWAPGrid\FoundationTests.mqh"

int OnInit()
  {
   return VGRunFoundationTests();
  }
void OnTick() {}
