//+------------------------------------------------------------------+
//|                                            BreakevenManager.mqh  |
//|              Move SL to entry +/- buffer, respecting STOPS_LEVEL |
//+------------------------------------------------------------------+
#ifndef PC_BREAKEVEN_MANAGER_MQH
#define PC_BREAKEVEN_MANAGER_MQH

#include <Trade/Trade.mqh>
#include "Common.mqh"
#include "Notifications.mqh"

class CBreakevenManager
{
public:
   // Move SL of `ticket` to its entry plus a directional `bufferPoints` offset.
   // Returns true on success or if SL is already at/beyond breakeven.
   static bool Apply(CTrade &trade, const ulong ticket, const int bufferPoints)
   {
      if(!PositionSelectByTicket(ticket))
         return false;

      const ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      const double entry   = PositionGetDouble(POSITION_PRICE_OPEN);
      const double curSL   = PositionGetDouble(POSITION_SL);
      const double curTP   = PositionGetDouble(POSITION_TP);
      const double point   = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      const int    digits  = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
      const long   stops   = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
      const double minDist = stops * point;

      double newSL = (type == POSITION_TYPE_BUY)
                     ? entry + bufferPoints * point
                     : entry - bufferPoints * point;

      // Clamp against broker minimum distance from current market price.
      const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(type == POSITION_TYPE_BUY)
      {
         const double minAllowed = bid - minDist;
         if(newSL > minAllowed)
            newSL = minAllowed;
         if(newSL <= curSL && curSL > 0.0)
         {
            CPCNotify::Info(StringFormat("BE skipped: ticket %I64u SL already %.*f",
                                         ticket, digits, curSL));
            return true;
         }
      }
      else
      {
         const double maxAllowed = ask + minDist;
         if(newSL < maxAllowed)
            newSL = maxAllowed;
         if(curSL > 0.0 && newSL >= curSL)
         {
            CPCNotify::Info(StringFormat("BE skipped: ticket %I64u SL already %.*f",
                                         ticket, digits, curSL));
            return true;
         }
      }

      newSL = NormalizeDouble(newSL, digits);

      if(!trade.PositionModify(ticket, newSL, curTP))
      {
         CPCNotify::Error(StringFormat("BE modify failed ticket=%I64u retcode=%u %s",
                                       ticket, trade.ResultRetcode(),
                                       trade.ResultRetcodeDescription()));
         return false;
      }

      CPCNotify::Event(StringFormat("Breakeven applied: ticket %I64u SL=%.*f",
                                    ticket, digits, newSL));
      return true;
   }
};

#endif // PC_BREAKEVEN_MANAGER_MQH
