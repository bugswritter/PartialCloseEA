//+------------------------------------------------------------------+
//|                                                PartialEngine.mqh |
//|        Per-ticket partial-close engine: one armed line per       |
//|        position, dragged independently.                          |
//+------------------------------------------------------------------+
#ifndef PC_PARTIAL_ENGINE_MQH
#define PC_PARTIAL_ENGINE_MQH

#include <Trade/Trade.mqh>
#include "Common.mqh"
#include "Notifications.mqh"
#include "LineManager.mqh"
#include "BreakevenManager.mqh"

struct PCEngineState
{
   ulong  ticket;
   double targetLots;
   double prevAsk;
   double prevBid;
   bool   active;       // slot in use
   bool   armed;        // line set, awaiting cross
   bool   fired;        // partial already executed
   bool   beApplied;
};

class CPartialEngine
{
public:
   static PCEngineState s_states[];

   // ---- Accessors ------------------------------------------------------
   static int FindIndex(const ulong ticket)
   {
      const int n = ArraySize(s_states);
      for(int i = 0; i < n; i++)
         if(s_states[i].active && s_states[i].ticket == ticket)
            return i;
      return -1;
   }

   static bool HasState(const ulong ticket) { return FindIndex(ticket) >= 0; }

   static double GetTargetLots(const ulong ticket)
   {
      const int idx = FindIndex(ticket);
      return (idx >= 0) ? s_states[idx].targetLots : 0.0;
   }

   static bool IsArmed(const ulong ticket)
   {
      const int idx = FindIndex(ticket);
      return idx >= 0 && s_states[idx].armed;
   }

   // ---- Lifecycle ------------------------------------------------------
   static int EnsureSlot(const ulong ticket)
   {
      int idx = FindIndex(ticket);
      if(idx >= 0) return idx;

      // Reuse first inactive slot
      const int n = ArraySize(s_states);
      for(int i = 0; i < n; i++)
      {
         if(!s_states[i].active)
         {
            ResetSlot(i, ticket);
            return i;
         }
      }
      ArrayResize(s_states, n + 1);
      ResetSlot(n, ticket);
      return n;
   }

   // Bind a fresh partial line to `ticket` at `linePrice` for `percent`% volume.
   static bool Arm(CTrade &trade,
                   const ulong ticket,
                   const double percent,
                   const double linePrice)
   {
      if(!PositionSelectByTicket(ticket))
         return false;

      const double volume = PositionGetDouble(POSITION_VOLUME);
      const double lots   = NormalizeVolume(volume * percent / 100.0, volume);
      if(lots <= 0.0)
      {
         CPCNotify::Warn(StringFormat(
            "Cannot arm partial: %.1f%% of %.4f rounds to zero (min lot=%.4f, step=%.4f)",
            percent, volume,
            SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN),
            SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP)));
         return false;
      }

      if(!CLineManager::SetPartialLine(ticket, linePrice, lots, false))
         return false;

      const int idx = EnsureSlot(ticket);
      s_states[idx].targetLots = lots;
      s_states[idx].prevAsk    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      s_states[idx].prevBid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      s_states[idx].armed      = true;
      s_states[idx].fired      = false;
      s_states[idx].beApplied  = false;

      GlobalVariableSet(PC_GvLot(ticket), lots);
      GlobalVariableSet(PC_GvPrice(ticket), linePrice);
      GlobalVariableSet(PC_GvFired(ticket), 0.0);
      return true;
   }

   // Restore a slot for `ticket` from saved GlobalVariables (reload safety).
   static bool Restore(const ulong ticket)
   {
      if(!GlobalVariableCheck(PC_GvLot(ticket)) ||
         !GlobalVariableCheck(PC_GvPrice(ticket)))
         return false;
      const double lots  = GlobalVariableGet(PC_GvLot(ticket));
      const double price = GlobalVariableGet(PC_GvPrice(ticket));
      const bool   fired = (GlobalVariableCheck(PC_GvFired(ticket)) &&
                            GlobalVariableGet(PC_GvFired(ticket)) > 0.5);
      const bool   beApp = (GlobalVariableCheck(PC_GvBe(ticket)) &&
                            GlobalVariableGet(PC_GvBe(ticket)) > 0.5);

      CLineManager::SetPartialLine(ticket, price, lots, fired);

      const int idx = EnsureSlot(ticket);
      s_states[idx].targetLots = lots;
      s_states[idx].prevAsk    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      s_states[idx].prevBid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      s_states[idx].armed      = !fired;
      s_states[idx].fired      = fired;
      s_states[idx].beApplied  = beApp;
      return true;
   }

   // Tear down the line + GVs for one ticket.
   static void Disarm(const ulong ticket)
   {
      CLineManager::RemoveTicketLines(ticket);
      GlobalVariableDel(PC_GvLot(ticket));
      GlobalVariableDel(PC_GvPrice(ticket));
      GlobalVariableDel(PC_GvFired(ticket));
      GlobalVariableDel(PC_GvBe(ticket));
      const int idx = FindIndex(ticket);
      if(idx >= 0) s_states[idx].active = false;
   }

   // Per-tick check across every armed slot.  Returns count of fires.
   static int Process(CTrade &trade, const bool beEnabled, const int beBufferPoints)
   {
      int fires = 0;
      const int n = ArraySize(s_states);
      for(int i = 0; i < n; i++)
      {
         if(!s_states[i].active || !s_states[i].armed || s_states[i].fired)
            continue;
         if(ProcessOne(trade, i, beEnabled, beBufferPoints))
            fires++;
      }
      return fires;
   }

private:
   static void ResetSlot(const int idx, const ulong ticket)
   {
      s_states[idx].ticket     = ticket;
      s_states[idx].targetLots = 0.0;
      s_states[idx].prevAsk    = 0.0;
      s_states[idx].prevBid    = 0.0;
      s_states[idx].active     = true;
      s_states[idx].armed      = false;
      s_states[idx].fired      = false;
      s_states[idx].beApplied  = false;
   }

   static bool ProcessOne(CTrade &trade, const int idx,
                          const bool beEnabled, const int beBufferPoints)
   {
      const ulong ticket = s_states[idx].ticket;
      if(!PositionSelectByTicket(ticket))
         return false;

      const double linePrice = CLineManager::GetPartialPrice(ticket);
      if(linePrice <= 0.0) return false;

      const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      const ENUM_POSITION_TYPE type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      const bool crossed = (type == POSITION_TYPE_BUY)
         ? (s_states[idx].prevAsk < linePrice && ask >= linePrice)
         : (s_states[idx].prevBid > linePrice && bid <= linePrice);

      s_states[idx].prevAsk = ask;
      s_states[idx].prevBid = bid;
      if(!crossed) return false;

      if(!ExecutePartial(trade, ticket, s_states[idx].targetLots))
         return false;

      s_states[idx].fired = true;
      s_states[idx].armed = false;
      GlobalVariableSet(PC_GvFired(ticket), 1.0);
      CLineManager::MarkTriggered(ticket);

      if(beEnabled && !s_states[idx].beApplied)
      {
         if(CBreakevenManager::Apply(trade, ticket, beBufferPoints))
         {
            s_states[idx].beApplied = true;
            GlobalVariableSet(PC_GvBe(ticket), 1.0);
            if(PositionSelectByTicket(ticket))
            {
               const double sl = PositionGetDouble(POSITION_SL);
               if(sl > 0.0)
                  CLineManager::EnsureBreakevenLine(ticket, sl);
            }
         }
      }
      return true;
   }

   static double NormalizeVolume(const double requested, const double remaining)
   {
      const double rawStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      const double step    = (rawStep > 0.0) ? rawStep : 0.01;
      const double minV    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
      const double maxV    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);

      double v = MathMin(requested, remaining);
      v = MathFloor(v / step) * step;
      if(v < minV) v = 0.0;
      if(v > maxV) v = maxV;
      if(v > remaining) v = remaining;

      // If closing `v` would leave a remainder below the broker's min lot,
      // the broker will reject the partial - promote to a full close instead.
      const double leftover = remaining - v;
      if(v > 0.0 && leftover > 0.0 && leftover < minV - step * 0.5)
         v = remaining;

      return NormalizeDouble(v, 8);
   }

   // Return the broker's preferred + supported fallback filling modes.
   static int SymbolFillings(ENUM_ORDER_TYPE_FILLING &out[])
   {
      const long mask = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
      ArrayResize(out, 0);
      // Most reliable for market closes first; fall back to broker-allowed modes.
      AppendIfAllowed(out, mask, ORDER_FILLING_RETURN);
      AppendIfAllowed(out, mask, ORDER_FILLING_IOC);
      AppendIfAllowed(out, mask, ORDER_FILLING_FOK);
      if(ArraySize(out) == 0)
      {
         ArrayResize(out, 1);
         out[0] = ORDER_FILLING_RETURN;
      }
      return ArraySize(out);
   }

   static void AppendIfAllowed(ENUM_ORDER_TYPE_FILLING &arr[],
                               const long mask,
                               const ENUM_ORDER_TYPE_FILLING f)
   {
      const long flag = (f == ORDER_FILLING_FOK)    ? SYMBOL_FILLING_FOK
                       :(f == ORDER_FILLING_IOC)    ? SYMBOL_FILLING_IOC
                       : 0; // RETURN is implicitly available on most brokers
      if(f == ORDER_FILLING_RETURN || (mask & flag) != 0)
      {
         const int n = ArraySize(arr);
         ArrayResize(arr, n + 1);
         arr[n] = f;
      }
   }

   static bool ExecutePartial(CTrade &trade, const ulong ticket, double volume)
   {
      if(!PositionSelectByTicket(ticket)) return false;

      // Pre-flight: catch the obvious "can't trade right now" cases up front
      // so the user gets a clear message instead of N retries hitting 10027/10017.
      if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      {
         CPCNotify::Error("Cannot close: AlgoTrading button is OFF on the toolbar (terminal-level).");
         return false;
      }
      if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      {
         CPCNotify::Error("Cannot close: 'Allow Algo Trading' is OFF in this EA's properties.");
         return false;
      }
      if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      {
         CPCNotify::Error("Cannot close: trading is disabled for this account/server.");
         return false;
      }
      if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      {
         CPCNotify::Error("Cannot close: account does not allow expert advisors to trade.");
         return false;
      }

      const double remaining = PositionGetDouble(POSITION_VOLUME);
      const double step      = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      const bool   fullClose = (MathAbs(volume - remaining) < step * 0.5);

      ENUM_ORDER_TYPE_FILLING fills[];
      const int fillCount = SymbolFillings(fills);

      uint   lastCode = 0;
      string lastDesc = "";
      ENUM_ORDER_TYPE_FILLING lastFill = (ENUM_ORDER_TYPE_FILLING)-1;

      // Try each allowed filling mode; for transient errors retry up to 3x per mode.
      for(int f = 0; f < fillCount; f++)
      {
         trade.SetTypeFilling(fills[f]);
         for(int attempt = 1; attempt <= 3; attempt++)
         {
            const bool ok = fullClose
                            ? trade.PositionClose(ticket)
                            : trade.PositionClosePartial(ticket, volume);
            const uint code = trade.ResultRetcode();
            lastCode = code;
            lastDesc = trade.ResultRetcodeDescription();
            lastFill = fills[f];

            if(ok)
            {
               CPCNotify::Event(StringFormat(
                  "Partial filled: ticket %I64u closed %.2f lot (retcode=%u, fill=%d)",
                  ticket, volume, code, fills[f]));
               return true;
            }

            CPCNotify::Warn(StringFormat(
               "Close failed: ticket=%I64u vol=%.4f remaining=%.4f fill=%d attempt=%d retcode=%u %s",
               ticket, volume, remaining, fills[f], attempt, code, lastDesc));

            // Filling-mode rejection: skip retries and try the next mode.
            if(code == TRADE_RETCODE_INVALID_FILL) break;
            // Hard rejections: not worth retrying or trying other fillings.
            if(code == TRADE_RETCODE_TRADE_DISABLED ||
               code == TRADE_RETCODE_MARKET_CLOSED ||
               code == TRADE_RETCODE_NO_MONEY ||
               code == TRADE_RETCODE_INVALID_VOLUME ||
               code == TRADE_RETCODE_INVALID_CLOSE_VOLUME ||
               code == TRADE_RETCODE_INVALID_STOPS ||
               code == TRADE_RETCODE_POSITION_CLOSED ||
               code == TRADE_RETCODE_FIFO_CLOSE ||
               code == TRADE_RETCODE_CLOSE_ONLY ||
               code == TRADE_RETCODE_LIMIT_VOLUME ||
               code == TRADE_RETCODE_HEDGE_PROHIBITED)
            {
               CPCNotify::Error(StringFormat(
                  "Partial aborted: ticket %I64u retcode=%u (%s) volume=%.4f remaining=%.4f",
                  ticket, code, lastDesc, volume, remaining));
               return false;
            }

            Sleep(200);
            if(!PositionSelectByTicket(ticket)) return false;
         }
      }
      CPCNotify::Error(StringFormat(
         "Partial aborted: ticket %I64u last retcode=%u (%s) fill=%d volume=%.4f remaining=%.4f min=%.4f step=%.4f",
         ticket, lastCode, lastDesc, lastFill, volume, remaining,
         SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN),
         SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP)));
      return false;
   }
};

PCEngineState CPartialEngine::s_states[];

#endif // PC_PARTIAL_ENGINE_MQH
