#ifndef VWAP_GRID_BROKER_CONSTRAINTS_MQH
#define VWAP_GRID_BROKER_CONSTRAINTS_MQH
#include "BasketPlan.mqh"

ENUM_ORDER_TYPE VGOrderType(const VG_DIRECTION direction)
  {
   return direction==VG_BUY ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
  }

bool VGTradeAllowed()
  {
   return MQLInfoInteger(MQL_TRADE_ALLOWED) &&
          AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) && AccountInfoInteger(ACCOUNT_TRADE_EXPERT) &&
          (MQLInfoInteger(MQL_TESTER) || TerminalInfoInteger(TERMINAL_TRADE_ALLOWED));
  }

bool VGFilling(const string symbol,ENUM_ORDER_TYPE_FILLING &filling)
  {
   const long flags=SymbolInfoInteger(symbol,SYMBOL_FILLING_MODE);
   const long mode=SymbolInfoInteger(symbol,SYMBOL_TRADE_EXEMODE);
   // Prefer IOC: no outstanding unfilled remainder after a partial fill.
   if((flags&SYMBOL_FILLING_IOC)!=0 || mode==SYMBOL_TRADE_EXECUTION_REQUEST ||
      mode==SYMBOL_TRADE_EXECUTION_INSTANT)
     { filling=ORDER_FILLING_IOC; return true; }
   if((flags&SYMBOL_FILLING_FOK)!=0)
     { filling=ORDER_FILLING_FOK; return true; }
   // Do not leave a market-order remainder working without reconciliation.
   return false;
  }

bool VGStopValid(const string symbol,const VG_DIRECTION direction,const MqlTick &tick,const double stop)
  {
   const double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   const double size=SymbolInfoDouble(symbol,SYMBOL_TRADE_TICK_SIZE);
   if(point<=0.0 || size<=0.0 || !VGValidNumber(stop) || stop==0.0) return false;
   const double stops=(double)SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL)*point;
   const double freeze=(double)SymbolInfoInteger(symbol,SYMBOL_TRADE_FREEZE_LEVEL)*point;
   const double distance=(direction==VG_BUY ? tick.bid-stop : stop-tick.ask);
   return distance>=size*0.999999 && distance+size*1e-8>=stops &&
          (freeze<=0.0 || distance>freeze);
  }

bool VGDefiniteReject(const uint code)
  {
   return code==TRADE_RETCODE_REJECT || code==TRADE_RETCODE_REQUOTE ||
          code==TRADE_RETCODE_INVALID || code==TRADE_RETCODE_INVALID_VOLUME ||
          code==TRADE_RETCODE_INVALID_PRICE || code==TRADE_RETCODE_INVALID_STOPS ||
          code==TRADE_RETCODE_TRADE_DISABLED || code==TRADE_RETCODE_MARKET_CLOSED ||
          code==TRADE_RETCODE_NO_MONEY || code==TRADE_RETCODE_PRICE_CHANGED ||
          code==TRADE_RETCODE_PRICE_OFF || code==TRADE_RETCODE_INVALID_FILL ||
          code==TRADE_RETCODE_LIMIT_VOLUME || code==TRADE_RETCODE_LIMIT_POSITIONS ||
          code==TRADE_RETCODE_TOO_MANY_REQUESTS || code==TRADE_RETCODE_FROZEN;
  }

bool VGCheckRequest(const MqlTradeRequest &request)
  {
   MqlTradeCheckResult check;
   ZeroMemory(check);
   if(!OrderCheck(request,check))
     {
      PrintFormat("VWAP Grid: OrderCheck rejected %u %s",check.retcode,check.comment);
      return false;
     }
   return check.retcode==0 || check.retcode==TRADE_RETCODE_DONE;
  }

#endif
