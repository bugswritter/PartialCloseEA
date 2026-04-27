//+------------------------------------------------------------------+
//|                                                  LineManager.mqh |
//|       One draggable partial line + optional BE line per ticket   |
//+------------------------------------------------------------------+
#ifndef PC_LINE_MANAGER_MQH
#define PC_LINE_MANAGER_MQH

#include "Common.mqh"
#include "Notifications.mqh"

class CLineManager
{
public:
   // Create or move the partial line for `ticket` to `price` with label
   // showing the lot size that will be closed.
   static bool SetPartialLine(const ulong ticket,
                              const double price,
                              const double lots,
                              const bool triggered)
   {
      const string name = PC_LineName(ticket);
      if(ObjectFind(0, name) < 0)
      {
         if(!ObjectCreate(0, name, OBJ_HLINE, 0, 0, price))
         {
            CPCNotify::Error(StringFormat("Failed to create line %s err=%d",
                                          name, GetLastError()));
            return false;
         }
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, true);
         ObjectSetInteger(0, name, OBJPROP_HIDDEN, false);
         ObjectSetInteger(0, name, OBJPROP_BACK, false);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
      }
      ObjectSetDouble(0, name, OBJPROP_PRICE, price);
      ObjectSetInteger(0, name, OBJPROP_COLOR,
                       triggered ? PC_COLOR_DONE : PC_COLOR_PENDING);
      ObjectSetInteger(0, name, OBJPROP_STYLE,
                       triggered ? STYLE_DOT : STYLE_SOLID);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, !triggered);
      ObjectSetString(0, name, OBJPROP_TEXT,
                      StringFormat("Partial: %.2f lot", lots));
      ChartRedraw(0);
      return true;
   }

   static bool HasPartialLine(const ulong ticket)
   {
      return ObjectFind(0, PC_LineName(ticket)) >= 0;
   }

   static double GetPartialPrice(const ulong ticket)
   {
      const string name = PC_LineName(ticket);
      if(ObjectFind(0, name) < 0)
         return 0.0;
      return ObjectGetDouble(0, name, OBJPROP_PRICE);
   }

   static void MarkTriggered(const ulong ticket)
   {
      const string name = PC_LineName(ticket);
      if(ObjectFind(0, name) < 0) return;
      ObjectSetInteger(0, name, OBJPROP_COLOR, PC_COLOR_DONE);
      ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ChartRedraw(0);
   }

   static void EnsureBreakevenLine(const ulong ticket, const double price)
   {
      const string name = PC_BeLineName(ticket);
      if(ObjectFind(0, name) < 0)
      {
         if(!ObjectCreate(0, name, OBJ_HLINE, 0, 0, price))
         {
            CPCNotify::Error(StringFormat("Failed to create BE line %s err=%d",
                                          name, GetLastError()));
            return;
         }
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, name, OBJPROP_HIDDEN, false);
         ObjectSetInteger(0, name, OBJPROP_BACK, true);
         ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
      }
      ObjectSetDouble(0, name, OBJPROP_PRICE, price);
      ObjectSetInteger(0, name, OBJPROP_COLOR, PC_COLOR_BE);
      ObjectSetString(0, name, OBJPROP_TEXT, "Breakeven");
      ChartRedraw(0);
   }

   static void RemoveTicketLines(const ulong ticket)
   {
      ObjectDelete(0, PC_LineName(ticket));
      ObjectDelete(0, PC_BeLineName(ticket));
      ChartRedraw(0);
   }

   static void RemoveAllManagedObjects()
   {
      const int total = ObjectsTotal(0);
      for(int i = total - 1; i >= 0; i--)
      {
         const string name = ObjectName(0, i);
         if(StringSubstr(name, 0, StringLen(PC_OBJ_PREFIX)) == PC_OBJ_PREFIX)
            ObjectDelete(0, name);
      }
      ChartRedraw(0);
   }
};

#endif // PC_LINE_MANAGER_MQH
