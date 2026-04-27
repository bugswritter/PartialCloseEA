//+------------------------------------------------------------------+
//|                                                Notifications.mqh |
//|                Print / Alert / Push wrappers for PartialCloseEA  |
//+------------------------------------------------------------------+
#ifndef PC_NOTIFICATIONS_MQH
#define PC_NOTIFICATIONS_MQH

class CPCNotify
{
public:
   static bool s_alert;
   static bool s_push;

   static void Configure(const bool alertEnabled, const bool pushEnabled)
   {
      s_alert = alertEnabled;
      s_push  = pushEnabled;
   }

   static void Info(const string message)
   {
      Print("[PC] ", message);
   }

   static void Warn(const string message)
   {
      PrintFormat("[PC][WARN] %s", message);
   }

   static void Error(const string message)
   {
      PrintFormat("[PC][ERROR] %s", message);
      if(s_alert)
         Alert("[PC] ", message);
   }

   static void Event(const string message)
   {
      Print("[PC] ", message);
      if(s_alert)
         Alert("[PC] ", message);
      if(s_push)
         SendNotification(message);
   }
};

bool CPCNotify::s_alert = true;
bool CPCNotify::s_push  = false;

#endif // PC_NOTIFICATIONS_MQH
