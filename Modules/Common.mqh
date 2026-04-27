//+------------------------------------------------------------------+
//|                                                       Common.mqh |
//|                          Shared constants for the PartialCloseEA |
//+------------------------------------------------------------------+
#ifndef PC_COMMON_MQH
#define PC_COMMON_MQH

#define PC_OBJ_PREFIX     "PC_"
#define PC_PANEL_PREFIX   "PCpanel_"
#define PC_GV_PREFIX      "PCgv_"

#define PC_COLOR_PENDING  clrGold
#define PC_COLOR_DONE     clrLimeGreen
#define PC_COLOR_BE       clrTomato
#define PC_PANEL_BG       C'30,30,40'
#define PC_PANEL_FG       clrWhiteSmoke
#define PC_PANEL_BTN_ON   C'40,90,40'
#define PC_PANEL_BTN_OFF  C'90,40,40'

// Chart object names (one partial line + optional BE line per ticket).
string PC_LineName(const ulong ticket)
{
   return StringFormat("%s%I64u_PARTIAL", PC_OBJ_PREFIX, ticket);
}

string PC_BeLineName(const ulong ticket)
{
   return StringFormat("%s%I64u_BE", PC_OBJ_PREFIX, ticket);
}

// Panel object names.
#define PC_PANEL_BG_NAME        PC_PANEL_PREFIX "bg"
#define PC_PANEL_TITLE_NAME     PC_PANEL_PREFIX "title"
#define PC_PANEL_TRADE_NAME     PC_PANEL_PREFIX "trade"
#define PC_PANEL_PREV_BTN       PC_PANEL_PREFIX "prevbtn"
#define PC_PANEL_NEXT_BTN       PC_PANEL_PREFIX "nextbtn"
#define PC_PANEL_PCT_LABEL      PC_PANEL_PREFIX "pctlbl"
#define PC_PANEL_PCT_EDIT       PC_PANEL_PREFIX "pctedit"
#define PC_PANEL_SET_BTN        PC_PANEL_PREFIX "setbtn"
#define PC_PANEL_CLEAR_BTN      PC_PANEL_PREFIX "clearbtn"
#define PC_PANEL_BE_BTN         PC_PANEL_PREFIX "bebtn"
#define PC_PANEL_MSG_NAME       PC_PANEL_PREFIX "msg"

// GlobalVariable keys (per-ticket persistence so a restart restores the line).
string PC_GvLot(const ulong ticket)   { return StringFormat("%s%I64u_LOT",   PC_GV_PREFIX, ticket); }
string PC_GvPrice(const ulong ticket) { return StringFormat("%s%I64u_PRICE", PC_GV_PREFIX, ticket); }
string PC_GvBe(const ulong ticket)    { return StringFormat("%s%I64u_BE",    PC_GV_PREFIX, ticket); }
string PC_GvFired(const ulong ticket) { return StringFormat("%s%I64u_F",     PC_GV_PREFIX, ticket); }

// Cross-session settings (panel toggles).
#define PC_GV_BE_TOGGLE   PC_GV_PREFIX "BE_ENABLED"

// Returns true if `gvName` is a per-ticket key and writes the parsed ticket.
bool PC_TryParseGvTicket(const string gvName, ulong &ticket)
{
   ticket = 0;
   const int p = StringLen(PC_GV_PREFIX);
   if(StringSubstr(gvName, 0, p) != PC_GV_PREFIX) return false;
   const string rest = StringSubstr(gvName, p);
   const int sep = StringFind(rest, "_");
   if(sep <= 0) return false;
   const string head = StringSubstr(rest, 0, sep);
   const string tail = StringSubstr(rest, sep + 1);
   // Reject the BE_ENABLED settings key.
   if(head == "BE" && tail == "ENABLED") return false;
   // Per-ticket keys: head is a numeric ticket.
   ticket = (ulong)StringToInteger(head);
   return ticket > 0;
}

bool PC_IsManagedObject(const string objName)
{
   const int p = StringLen(PC_OBJ_PREFIX);
   if(StringSubstr(objName, 0, p) == PC_OBJ_PREFIX) return true;
   const int q = StringLen(PC_PANEL_PREFIX);
   return StringSubstr(objName, 0, q) == PC_PANEL_PREFIX;
}

bool PC_IsPartialLine(const string objName, ulong &ticket)
{
   ticket = 0;
   const int p = StringLen(PC_OBJ_PREFIX);
   if(StringSubstr(objName, 0, p) != PC_OBJ_PREFIX) return false;
   const string rest = StringSubstr(objName, p);
   const int sep = StringFind(rest, "_");
   if(sep <= 0) return false;
   if(StringSubstr(rest, sep + 1) != "PARTIAL") return false;
   ticket = (ulong)StringToInteger(StringSubstr(rest, 0, sep));
   return true;
}

#endif // PC_COMMON_MQH
