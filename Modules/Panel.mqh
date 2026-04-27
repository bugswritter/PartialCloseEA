//+------------------------------------------------------------------+
//|                                                        Panel.mqh |
//|       On-chart control panel: percent input + buttons            |
//+------------------------------------------------------------------+
#ifndef PC_PANEL_MQH
#define PC_PANEL_MQH

#include "Common.mqh"

class CPanel
{
public:
   //--- Layout (pixels, anchored top-left of chart)
   static int s_x;        // left
   static int s_y;        // top
   static int s_width;
   static int s_rowH;
   static int s_padding;

   //--- Build the panel (idempotent: recreates if missing).
   static void Build()
   {
      const int rows = 8;
      const long chartH = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
      s_width   = 240;
      s_rowH    = 24;
      s_padding = 8;
      s_x       = 12;
      s_y       = (int)((chartH - (s_padding * 2 + s_rowH * rows)) / 2);
      if(s_y < 30) s_y = 30;

      const int totalH = s_padding * 2 + s_rowH * rows;
      const int innerW = s_width - s_padding * 2;
      const int navW   = (innerW - 6) / 2;   // half width minus gutter

      Background(PC_PANEL_BG_NAME, s_x, s_y, s_width, totalH);
      LabelObj(PC_PANEL_TITLE_NAME, s_x + s_padding, s_y + s_padding,
               "Partial Close", 11, true);

      LabelObj(PC_PANEL_TRADE_NAME, s_x + s_padding, s_y + s_padding + s_rowH * 1,
               "No active trade", 9, false);

      ButtonObj(PC_PANEL_PREV_BTN, s_x + s_padding,
                s_y + s_padding + s_rowH * 2, navW, 20,
                "< Prev", clrWhite, C'60,60,80');
      ButtonObj(PC_PANEL_NEXT_BTN, s_x + s_padding + navW + 6,
                s_y + s_padding + s_rowH * 2, navW, 20,
                "Next >", clrWhite, C'60,60,80');

      LabelObj(PC_PANEL_PCT_LABEL, s_x + s_padding, s_y + s_padding + s_rowH * 3,
               "Close %:", 9, false);
      EditObj(PC_PANEL_PCT_EDIT, s_x + s_padding + 70,
              s_y + s_padding + s_rowH * 3 - 2, 90, 18, "50");

      ButtonObj(PC_PANEL_SET_BTN, s_x + s_padding,
                s_y + s_padding + s_rowH * 4, innerW, 22,
                "Set Partial", clrWhite, C'40,80,140');

      ButtonObj(PC_PANEL_CLEAR_BTN, s_x + s_padding,
                s_y + s_padding + s_rowH * 5, innerW, 22,
                "Clear Partial", clrWhite, C'80,80,80');

      ButtonObj(PC_PANEL_BE_BTN, s_x + s_padding,
                s_y + s_padding + s_rowH * 6, innerW, 22,
                "Breakeven: ON", clrWhite, PC_PANEL_BTN_ON);

      LabelObj(PC_PANEL_MSG_NAME, s_x + s_padding,
               s_y + s_padding + s_rowH * 7, "Ready.", 8, false);

      ChartRedraw(0);
   }

   static void Destroy()
   {
      const int n = ObjectsTotal(0);
      for(int i = n - 1; i >= 0; i--)
      {
         const string nm = ObjectName(0, i);
         if(StringSubstr(nm, 0, StringLen(PC_PANEL_PREFIX)) == PC_PANEL_PREFIX)
            ObjectDelete(0, nm);
      }
      ChartRedraw(0);
   }

   //--- Read/write helpers
   static double GetPercent()
   {
      const string s = ObjectGetString(0, PC_PANEL_PCT_EDIT, OBJPROP_TEXT);
      const double v = StringToDouble(s);
      return v;
   }

   static void SetTradeText(const string text)
   {
      ObjectSetString(0, PC_PANEL_TRADE_NAME, OBJPROP_TEXT, text);
   }

   static void SetMessage(const string text)
   {
      ObjectSetString(0, PC_PANEL_MSG_NAME, OBJPROP_TEXT, text);
   }

   static void SetBreakevenButton(const bool on)
   {
      ObjectSetString(0, PC_PANEL_BE_BTN, OBJPROP_TEXT,
                      on ? "Breakeven: ON" : "Breakeven: OFF");
      ObjectSetInteger(0, PC_PANEL_BE_BTN, OBJPROP_BGCOLOR,
                       on ? PC_PANEL_BTN_ON : PC_PANEL_BTN_OFF);
   }

   static void ResetButton(const string name)
   {
      // Buttons stay "pressed" after click in MT5; release them.
      ObjectSetInteger(0, name, OBJPROP_STATE, false);
   }

private:
   static void Background(const string name, const int x, const int y,
                          const int w, const int h)
   {
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, PC_PANEL_BG);
      ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clrSilver);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 0);
   }

   static void LabelObj(const string name, const int x, const int y,
                        const string text, const int fontSize, const bool bold)
   {
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_COLOR, PC_PANEL_FG);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
      ObjectSetString(0, name, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 1);
   }

   static void EditObj(const string name, const int x, const int y,
                       const int w, const int h, const string text)
   {
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrWhite);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clrBlack);
      ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrGray);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial");
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetInteger(0, name, OBJPROP_ALIGN, ALIGN_CENTER);
      ObjectSetInteger(0, name, OBJPROP_READONLY, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 1);
   }

   static void ButtonObj(const string name, const int x, const int y,
                         const int w, const int h, const string text,
                         const color fg, const color bg)
   {
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_COLOR, fg);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrGray);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetInteger(0, name, OBJPROP_STATE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 1);
   }
};

int CPanel::s_x       = 12;
int CPanel::s_y       = 200;
int CPanel::s_width   = 230;
int CPanel::s_rowH    = 24;
int CPanel::s_padding = 8;

#endif // PC_PANEL_MQH
