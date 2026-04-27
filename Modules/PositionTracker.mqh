//+------------------------------------------------------------------+
//|                                              PositionTracker.mqh |
//|       Enumerates open positions for the EA's symbol and magic    |
//+------------------------------------------------------------------+
#ifndef PC_POSITION_TRACKER_MQH
#define PC_POSITION_TRACKER_MQH

class CPositionTracker
{
public:
   // Fills `tickets` with positions on _Symbol whose magic matches
   // `magicFilter` (0 = any). Returns number of tickets found.
   static int Sync(const long magicFilter, ulong &tickets[])
   {
      ArrayResize(tickets, 0);
      const int total = PositionsTotal();
      for(int i = 0; i < total; i++)
      {
         const ulong ticket = PositionGetTicket(i);
         if(ticket == 0)
            continue;
         if(!PositionSelectByTicket(ticket))
            continue;
         if(PositionGetString(POSITION_SYMBOL) != _Symbol)
            continue;
         if(magicFilter != 0 && PositionGetInteger(POSITION_MAGIC) != magicFilter)
            continue;
         const int size = ArraySize(tickets);
         ArrayResize(tickets, size + 1);
         tickets[size] = ticket;
      }
      return ArraySize(tickets);
   }

   static bool IsOpen(const ulong ticket)
   {
      return PositionSelectByTicket(ticket);
   }
};

#endif // PC_POSITION_TRACKER_MQH
