//+------------------------------------------------------------------+
//|                                              PartialCloseEA.mq5 |
//|        On-chart panel: pick a position, type % to close, drag    |
//|        the line, optional auto-breakeven afterwards.             |
//+------------------------------------------------------------------+
#property copyright "PartialCloseEA"
#property version   "2.10"
#property description "Visual partial-close panel with per-position selection"

#include <Trade/Trade.mqh>

#include "Modules/Common.mqh"
#include "Modules/Notifications.mqh"
#include "Modules/PositionTracker.mqh"
#include "Modules/LineManager.mqh"
#include "Modules/BreakevenManager.mqh"
#include "Modules/PartialEngine.mqh"
#include "Modules/Panel.mqh"

//=== INPUTS ========================================================
input long   MagicNumber                  = 0;     // 0 = monitor all positions
input bool   AlertOnPartialClose          = true;
input bool   PushNotification             = false;
input int    BreakevenBufferPoints        = 5;
input int    DefaultPartialDistancePoints = 200;
input double DefaultClosePercent          = 50.0;
input bool   DefaultBreakevenEnabled      = true;

CTrade gTrade;
bool   gBreakevenEnabled = true;
ulong  gSelectedTicket   = 0;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
int GetSortedTickets(ulong &out[])
{
   ulong tickets[];
   const int n = CPositionTracker::Sync(MagicNumber, tickets);
   if(n == 0) { ArrayResize(out, 0); return 0; }
   for(int i = 1; i < n; i++)            // simple insertion sort by ticket asc
   {
      const ulong key = tickets[i];
      int j = i - 1;
      while(j >= 0 && tickets[j] > key) { tickets[j + 1] = tickets[j]; j--; }
      tickets[j + 1] = key;
   }
   ArrayResize(out, n);
   for(int i = 0; i < n; i++) out[i] = tickets[i];
   return n;
}

int IndexOfTicket(const ulong &arr[], const ulong t)
{
   const int n = ArraySize(arr);
   for(int i = 0; i < n; i++) if(arr[i] == t) return i;
   return -1;
}

double DefaultLinePrice(const ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return 0.0;
   const ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   const double entry = PositionGetDouble(POSITION_PRICE_OPEN);
   const double tp    = PositionGetDouble(POSITION_TP);
   const double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if(tp > 0.0) return entry + (tp - entry) * 0.5;
   const int sign = (type == POSITION_TYPE_BUY) ? +1 : -1;
   return entry + sign * DefaultPartialDistancePoints * point;
}

// Highlights the selected ticket's line so the user sees which one
// the panel is pointing at.
void HighlightSelectedLine(const ulong selected)
{
   const int n = ArraySize(CPartialEngine::s_states);
   for(int i = 0; i < n; i++)
   {
      if(!CPartialEngine::s_states[i].active) continue;
      const ulong t = CPartialEngine::s_states[i].ticket;
      const string name = PC_LineName(t);
      if(ObjectFind(0, name) < 0) continue;
      ObjectSetInteger(0, name, OBJPROP_WIDTH, (t == selected) ? 2 : 1);
   }
   ChartRedraw(0);
}

void RefreshTradeStatus()
{
   ulong tickets[];
   const int n = GetSortedTickets(tickets);
   if(n == 0)
   {
      gSelectedTicket = 0;
      CPanel::SetTradeText("No active trade");
      return;
   }
   if(gSelectedTicket == 0 || IndexOfTicket(tickets, gSelectedTicket) < 0)
      gSelectedTicket = tickets[n - 1];   // most recent by default

   if(!PositionSelectByTicket(gSelectedTicket))
   {
      CPanel::SetTradeText("No active trade");
      return;
   }
   const ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   const double volume = PositionGetDouble(POSITION_VOLUME);
   const double entry  = PositionGetDouble(POSITION_PRICE_OPEN);
   const int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   const string side   = (type == POSITION_TYPE_BUY) ? "BUY" : "SELL";
   const int    pos    = IndexOfTicket(tickets, gSelectedTicket) + 1;
   const string armed  = CPartialEngine::IsArmed(gSelectedTicket) ? " *" : "";

   CPanel::SetTradeText(StringFormat("%s %.2f @ %.*f (%d/%d)%s",
                                     side, volume, digits, entry, pos, n, armed));
   HighlightSelectedLine(gSelectedTicket);
}

void CycleSelection(const int delta)
{
   ulong tickets[];
   const int n = GetSortedTickets(tickets);
   if(n == 0)
   {
      CPanel::SetMessage("No trades to select.");
      return;
   }
   int idx = IndexOfTicket(tickets, gSelectedTicket);
   if(idx < 0) idx = 0;
   idx = ((idx + delta) % n + n) % n;
   gSelectedTicket = tickets[idx];
   RefreshTradeStatus();
   CPanel::SetMessage(StringFormat("Selected position %d/%d (ticket %I64u)",
                                   idx + 1, n, gSelectedTicket));
}

void HandleSetPartial()
{
   if(gSelectedTicket == 0)
   {
      CPanel::SetMessage("No active trade on this symbol.");
      return;
   }
   if(!PositionSelectByTicket(gSelectedTicket))
   {
      CPanel::SetMessage("Selected trade is no longer open.");
      return;
   }
   const double pct = CPanel::GetPercent();
   if(pct <= 0.0 || pct > 100.0)
   {
      CPanel::SetMessage("Enter a percent between 1 and 100.");
      return;
   }

   double linePrice = CLineManager::GetPartialPrice(gSelectedTicket);
   if(linePrice <= 0.0) linePrice = DefaultLinePrice(gSelectedTicket);

   if(!CPartialEngine::Arm(gTrade, gSelectedTicket, pct, linePrice))
   {
      CPanel::SetMessage(StringFormat("Could not arm %.1f%% (see Experts log).", pct));
      return;
   }
   const int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   CPanel::SetMessage(StringFormat("Armed %I64u: %.2f lot @ %.*f. Drag the line.",
                                   gSelectedTicket,
                                   CPartialEngine::GetTargetLots(gSelectedTicket),
                                   digits, linePrice));
   RefreshTradeStatus();
}

void HandleClearPartial()
{
   if(gSelectedTicket == 0 || !CPartialEngine::HasState(gSelectedTicket))
   {
      CPanel::SetMessage("Nothing to clear on selected trade.");
      return;
   }
   const ulong t = gSelectedTicket;
   CPartialEngine::Disarm(t);
   CPanel::SetMessage(StringFormat("Cleared partial for ticket %I64u.", t));
   RefreshTradeStatus();
}

void HandleBreakevenToggle()
{
   gBreakevenEnabled = !gBreakevenEnabled;
   CPanel::SetBreakevenButton(gBreakevenEnabled);
   SavePersistentSettings();
   CPanel::SetMessage(gBreakevenEnabled
                      ? "Breakeven will move SL after partial."
                      : "Breakeven disabled.");
}

void TryRestoreAllFromGv()
{
   ulong tickets[];
   GetSortedTickets(tickets);
   for(int i = 0; i < ArraySize(tickets); i++)
   {
      if(GlobalVariableCheck(PC_GvLot(tickets[i])))
         CPartialEngine::Restore(tickets[i]);
   }
}

// Remove GVs for tickets that are no longer open (e.g. a position closed
// while MT5 was not running, so OnTradeTransaction never fired).
void CleanupOrphanGvs()
{
   ulong live[];
   GetSortedTickets(live);

   const int total = GlobalVariablesTotal();
   string toDelete[];
   for(int i = 0; i < total; i++)
   {
      const string name = GlobalVariableName(i);
      ulong ticket;
      if(!PC_TryParseGvTicket(name, ticket)) continue;
      if(IndexOfTicket(live, ticket) >= 0) continue;

      const int n = ArraySize(toDelete);
      ArrayResize(toDelete, n + 1);
      toDelete[n] = name;
   }
   for(int i = 0; i < ArraySize(toDelete); i++)
      GlobalVariableDel(toDelete[i]);

   if(ArraySize(toDelete) > 0)
      CPCNotify::Info(StringFormat("Cleaned %d orphan GV(s) from closed positions",
                                   ArraySize(toDelete)));
}

void LoadPersistentSettings()
{
   if(GlobalVariableCheck(PC_GV_BE_TOGGLE))
      gBreakevenEnabled = (GlobalVariableGet(PC_GV_BE_TOGGLE) > 0.5);
   else
      gBreakevenEnabled = DefaultBreakevenEnabled;
}

void SavePersistentSettings()
{
   GlobalVariableSet(PC_GV_BE_TOGGLE, gBreakevenEnabled ? 1.0 : 0.0);
}

void DisarmStaleTickets(const ulong &liveTickets[])
{
   const int n = ArraySize(CPartialEngine::s_states);
   for(int i = 0; i < n; i++)
   {
      if(!CPartialEngine::s_states[i].active) continue;
      const ulong t = CPartialEngine::s_states[i].ticket;
      if(IndexOfTicket(liveTickets, t) < 0)
         CPartialEngine::Disarm(t);
   }
}

//+------------------------------------------------------------------+
//| Event handlers                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   CPCNotify::Configure(AlertOnPartialClose, PushNotification);

   if(BreakevenBufferPoints < 0)
   {
      CPCNotify::Error("BreakevenBufferPoints must be >= 0");
      return INIT_PARAMETERS_INCORRECT;
   }

   gTrade.SetExpertMagicNumber((ulong)(MagicNumber > 0 ? MagicNumber : 0));
   gTrade.SetMarginMode();
   gTrade.SetTypeFillingBySymbol(_Symbol);
   gTrade.SetDeviationInPoints(10);

   LoadPersistentSettings();

   CPanel::Build();
   CPanel::SetBreakevenButton(gBreakevenEnabled);
   ObjectSetString(0, PC_PANEL_PCT_EDIT, OBJPROP_TEXT,
                   DoubleToString(DefaultClosePercent, 1));

   CleanupOrphanGvs();
   TryRestoreAllFromGv();
   RefreshTradeStatus();

   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      CPanel::SetMessage("AlgoTrading button is OFF (toolbar). Click it to enable.");
   else if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      CPanel::SetMessage("'Allow Algo Trading' OFF in EA properties.");
   else if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ||
           !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      CPanel::SetMessage("Trading disabled for account/EA on the server.");
   else
      CPanel::SetMessage(gSelectedTicket == 0
         ? "Open a trade to begin."
         : "Use < Prev / Next > to pick a trade, then Set Partial.");

   EventSetTimer(1);
   CPCNotify::Info(StringFormat(
      "PartialCloseEA v2.10 ready on %s, magic=%I64d", _Symbol, MagicNumber));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(reason == REASON_REMOVE || reason == REASON_PROGRAM)
   {
      CPanel::Destroy();
      CLineManager::RemoveAllManagedObjects();
      CPCNotify::Info("EA removed: panel & lines deleted (state in GVs preserved).");
   }
   ChartRedraw(0);
}

void OnTick()
{
   ulong tickets[];
   GetSortedTickets(tickets);
   DisarmStaleTickets(tickets);
   CPartialEngine::Process(gTrade, gBreakevenEnabled, BreakevenBufferPoints);
   RefreshTradeStatus();
}

void OnTimer()
{
   ulong tickets[];
   GetSortedTickets(tickets);
   DisarmStaleTickets(tickets);
   RefreshTradeStatus();
}

void OnChartEvent(const int     id,
                  const long   &lparam,
                  const double &dparam,
                  const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(sparam == PC_PANEL_PREV_BTN)       { CycleSelection(-1); CPanel::ResetButton(PC_PANEL_PREV_BTN); }
      else if(sparam == PC_PANEL_NEXT_BTN)  { CycleSelection(+1); CPanel::ResetButton(PC_PANEL_NEXT_BTN); }
      else if(sparam == PC_PANEL_SET_BTN)   { HandleSetPartial(); CPanel::ResetButton(PC_PANEL_SET_BTN); }
      else if(sparam == PC_PANEL_CLEAR_BTN) { HandleClearPartial(); CPanel::ResetButton(PC_PANEL_CLEAR_BTN); }
      else if(sparam == PC_PANEL_BE_BTN)    { HandleBreakevenToggle(); CPanel::ResetButton(PC_PANEL_BE_BTN); }
      ChartRedraw(0);
      return;
   }

   if(id == CHARTEVENT_OBJECT_DRAG || id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      ulong ticket;
      if(!PC_IsPartialLine(sparam, ticket)) return;
      if(!PositionSelectByTicket(ticket)) return;

      const double newPrice = ObjectGetDouble(0, sparam, OBJPROP_PRICE);
      GlobalVariableSet(PC_GvPrice(ticket), newPrice);

      const ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      const double entry  = PositionGetDouble(POSITION_PRICE_OPEN);
      const int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
      const bool   wrong  = (type == POSITION_TYPE_BUY  && newPrice < entry) ||
                            (type == POSITION_TYPE_SELL && newPrice > entry);
      CPanel::SetMessage(wrong
         ? StringFormat("Warn: ticket %I64u line at %.*f is wrong side of entry",
                        ticket, digits, newPrice)
         : StringFormat("Ticket %I64u line moved to %.*f",
                        ticket, digits, newPrice));
   }
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest     &request,
                        const MqlTradeResult      &result)
{
   if(trans.symbol != _Symbol) return;
   if(trans.type   != TRADE_TRANSACTION_DEAL_ADD) return;
   const ulong positionId = trans.position;
   if(positionId == 0) return;
   if(!CPartialEngine::HasState(positionId)) return;
   if(PositionSelectByTicket(positionId)) return;   // still open after partial

   CPartialEngine::Disarm(positionId);
   if(positionId == gSelectedTicket) gSelectedTicket = 0;
   RefreshTradeStatus();
   CPanel::SetMessage(StringFormat("Ticket %I64u closed; partial cleared.", positionId));
}
