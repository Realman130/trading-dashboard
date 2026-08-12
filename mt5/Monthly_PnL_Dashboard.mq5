//+------------------------------------------------------------------+
//| Monthly_PnL_Dashboard.mq5                                        |
//| Dashboard theo dõi mục tiêu lợi nhuận ngày (% trên Balance)      |
//| - Ô Balance + Daily Percent Target (chỉnh trực tiếp trên chart)  |
//| - Lịch tháng: target tối thiểu / PnL thực tế / % ngày            |
//+------------------------------------------------------------------+
#property copyright "Monthly PnL Dashboard"
#property version   "2.12"
#property description "Dashboard mục tiêu % lợi nhuận ngày trên Balance"
#property indicator_chart_window
#property indicator_plots 0
#property indicator_buffers 0
#property strict

//----------------------------- Inputs ------------------------------//
input group "=== MUC TIEU NGAY ==="
input double InpDailyTargetPercent = 5.0;    // Daily % mặc định (có thể sửa trên chart)
input double InpPercentStep        = 0.5;    // Bước nhảy mỗi lần bấm nút +/-
input bool   InpUseFixedBalance    = false;  // Dùng Balance cố định thay vì account
input double InpFixedBalance       = 500.0;  // Balance cố định (khi bật ở trên)

input group "=== FILTERS ==="
input bool   InpUseSymbolFilter    = false;  // Chỉ theo dõi 1 symbol
input string InpSymbolFilter       = "";     // Rỗng = symbol chart hiện tại
input bool   InpUseMagicFilter     = false;  // Chỉ theo dõi 1 magic
input long   InpMagicFilter        = 0;      // Magic number

input group "=== REFRESH ==="
input int    InpTimerSeconds       = 5;      // Chu kỳ làm mới (giây)
input double InpBreakevenEpsilon   = 0.01;   // Ngưỡng coi như hòa vốn

input group "=== STYLE ==="
input string InpFontTitle          = "Segoe UI Semibold";
input string InpFontText           = "Segoe UI";
input string InpFontMono           = "Consolas";

//----------------------------- Theme --------------------------------//
color CLR_BG           = C'10,14,28';
color CLR_PANEL        = C'15,22,40';
color CLR_PANEL_2      = C'18,26,48';
color CLR_PANEL_3      = C'20,30,54';
color CLR_BORDER       = C'36,49,83';
color CLR_BORDER_DIM   = C'28,38,64';
color CLR_TEXT         = clrWhite;
color CLR_MUTED        = C'166,176,196';
color CLR_GREEN        = C'74,222,128';
color CLR_GREEN_BG     = C'17,42,29';
color CLR_RED          = C'248,113,113';
color CLR_RED_BG       = C'48,20,25';
color CLR_TEAL         = C'45,212,191';
color CLR_TEAL_BG      = C'16,40,42';
color CLR_AMBER        = C'251,191,36';
color CLR_AMBER_BG     = C'45,34,15';
color CLR_BLUE         = C'96,165,250';
color CLR_NEUTRAL_BG   = C'14,20,36';

//----------------------------- Prefix ------------------------------//
string g_prefix = "MTDASH_";
string g_pct_edit_name = "MTDASH_DPCT_EDIT";

//----------------------------- State --------------------------------//
int    g_month_offset = 0;
string g_state_key = "";
string g_pct_state_key = "";
string g_input_seen_key = "";
string g_scope_label = "ALL";
string g_filter_symbol = "";
string g_currency = "";
string g_history_note = "";
bool   g_rendering = false;
bool   g_editing_percent = false;   // Đang gõ trong ô % → không refresh đè

int    g_selected_year = 0;
int    g_selected_month = 0;
int    g_days_in_month = 31;

double g_day_net[32];

double g_month_realized = 0.0;
int    g_days_hit_target = 0;
int    g_days_traded = 0;
double g_best_day = 0.0;
int    g_best_day_idx = 0;
double g_worst_day = 0.0;
int    g_worst_day_idx = 0;

double g_balance = 0.0;
double g_account_balance = 0.0;
double g_equity = 0.0;
double g_floating = 0.0;
double g_daily_target_percent = 5.0; // Giá trị runtime, chỉnh trên chart
double g_daily_target_money = 0.0;

//+------------------------------------------------------------------+
//| Utility                                                          |
//+------------------------------------------------------------------+
string Trim(const string s)
{
   string out = s;
   StringTrimLeft(out);
   StringTrimRight(out);
   return out;
}

string Upper(const string s)
{
   string out = s;
   StringToUpper(out);
   return out;
}

string MonthName(const int month)
{
   static string names[12] =
   {
      "January","February","March","April","May","June",
      "July","August","September","October","November","December"
   };
   if(month < 1 || month > 12)
      return "Unknown";
   return names[month - 1];
}

datetime MonthStartFromYearMonth(int year, int month)
{
   while(month > 12)
   {
      month -= 12;
      year++;
   }
   while(month < 1)
   {
      month += 12;
      year--;
   }

   MqlDateTime dt;
   dt.year = year;
   dt.mon  = month;
   dt.day  = 1;
   dt.hour = 0;
   dt.min  = 0;
   dt.sec  = 0;
   return StructToTime(dt);
}

datetime SelectedMonthStart()
{
   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);
   int year = now.year;
   int month = now.mon + g_month_offset;

   while(month > 12)
   {
      month -= 12;
      year++;
   }
   while(month < 1)
   {
      month += 12;
      year--;
   }

   return MonthStartFromYearMonth(year, month);
}

int DaysInMonth(const int year, const int month)
{
   int next_year = year;
   int next_month = month + 1;
   if(next_month > 12)
   {
      next_month = 1;
      next_year++;
   }
   datetime a = MonthStartFromYearMonth(year, month);
   datetime b = MonthStartFromYearMonth(next_year, next_month);
   return (int)((b - a) / 86400);
}

string FormatMoneySigned(const double value)
{
   string prefix = "";
   string suffix = "";
   if(StringLen(g_currency) > 0)
   {
      if(g_currency == "USD")
         prefix = "$";
      else
         suffix = " " + g_currency;
   }
   string sign = (value >= 0.0 ? "+" : "-");
   return StringFormat("%s%s%.2f%s", sign, prefix, MathAbs(value), suffix);
}

string FormatMoneyUnsigned(const double value)
{
   string prefix = "";
   string suffix = "";
   if(StringLen(g_currency) > 0)
   {
      if(g_currency == "USD")
         prefix = "$";
      else
         suffix = " " + g_currency;
   }
   return StringFormat("%s%.2f%s", prefix, MathAbs(value), suffix);
}

string FormatPercent(const double value, const int digits = 1)
{
   return StringFormat("%+.*f%%", digits, value);
}

string ScopeText()
{
   if(!InpUseSymbolFilter && !InpUseMagicFilter)
      return "ALL";

   string s = "";
   if(InpUseSymbolFilter)
      s = g_filter_symbol;

   if(InpUseMagicFilter)
   {
      string magic_txt = StringFormat("%I64d", (long)InpMagicFilter);
      if(StringLen(s) > 0)
         s += " | ";
      s += "MAGIC " + magic_txt;
   }

   return s;
}

bool MatchFilters(const string symbol, const long magic)
{
   if(InpUseSymbolFilter)
   {
      if(Upper(symbol) != g_filter_symbol)
         return false;
   }

   if(InpUseMagicFilter)
   {
      if(magic != InpMagicFilter)
         return false;
   }

   return true;
}

double DayPercentOnBalance(const double day_pnl)
{
   if(g_balance <= 0.0)
      return 0.0;
   return 100.0 * day_pnl / g_balance;
}

// Parse chuỗi ô edit: chấp nhận "5", "5%", "5.5", "," hoặc "."
bool ParsePercentText(const string text, double &out_percent)
{
   string s = Trim(text);
   if(StringLen(s) == 0)
      return false;

   StringReplace(s, "%", "");
   StringReplace(s, " ", "");
   StringReplace(s, ",", ".");

   double v = StringToDouble(s);
   if(v < 0.0)
      return false;
   if(v > 1000.0)
      return false;

   out_percent = v;
   return true;
}

//+------------------------------------------------------------------+
//| Chart object helpers                                             |
//+------------------------------------------------------------------+
bool DeleteObjectsByPrefix(const string prefix, const string keep_name = "")
{
   int total = ObjectsTotal(0);
   for(int i = total - 1; i >= 0; --i)
   {
      string name = ObjectName(0, i);
      if(StringFind(name, prefix) != 0)
         continue;
      if(StringLen(keep_name) > 0 && name == keep_name)
         continue;
      ObjectDelete(0, name);
   }
   return true;
}

bool CreateRectLabel(
   const string name,
   const int x,
   const int y,
   const int w,
   const int h,
   const color bg,
   const color border,
   const ENUM_BORDER_TYPE border_type = BORDER_FLAT,
   const long z_order = 1,
   const bool as_background = false
)
{
   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0))
         return false;
   }

   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, border_type);
   ObjectSetInteger(0, name, OBJPROP_BACK, as_background);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, z_order);
   return true;
}

bool CreateLabel(
   const string name,
   const int x,
   const int y,
   const string text,
   const color text_color,
   const int font_size,
   const string font_name,
   const ENUM_ANCHOR_POINT anchor = ANCHOR_LEFT_UPPER,
   const long z_order = 2,
   const bool selectable = false
)
{
   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0))
         return false;
   }

   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, text_color);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, font_size);
   ObjectSetString(0, name, OBJPROP_FONT, font_name);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, selectable);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, z_order);
   return true;
}

bool CreateButton(
   const string name,
   const int x,
   const int y,
   const int w,
   const int h,
   const string text,
   const color bg,
   const color text_color,
   const color border_color,
   const long z_order = 10
)
{
   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0))
         return false;
   }

   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, text_color);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, border_color);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_FONT, InpFontText);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, z_order);
   return true;
}

// Tạo lại ô EDIT từ đầu (luôn tạo SAU cùng để nằm trên cùng, nhận click)
bool RecreatePercentEdit(const int x, const int y, const int w, const int h)
{
   string name = g_pct_edit_name;

   // Xóa rồi tạo lại → chắc chắn nằm trên các rectangle label
   if(ObjectFind(0, name) >= 0)
      ObjectDelete(0, name);

   if(!ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0))
      return false;

   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrWhite);           // nền trắng — dễ thấy trên Wine
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrBlack);            // chữ đen
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, CLR_TEAL);
   ObjectSetInteger(0, name, OBJPROP_ALIGN, ALIGN_CENTER);
   ObjectSetInteger(0, name, OBJPROP_READONLY, false);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 14);
   ObjectSetString(0, name, OBJPROP_FONT, InpFontMono);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, false);            // hiện trong Objects list
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 100);
   ObjectSetString(0, name, OBJPROP_TEXT, StringFormat("%.1f", g_daily_target_percent));
   return true;
}

void AdjustDailyPercent(const double delta)
{
   double next = g_daily_target_percent + delta;
   if(next < 0.0)
      next = 0.0;
   if(next > 1000.0)
      next = 1000.0;

   // Làm tròn 1 chữ số thập phân để tránh 4.999999
   next = MathRound(next * 10.0) / 10.0;
   g_daily_target_percent = next;
   SavePercentState();
}

// Lưu tọa độ ô % để tạo control SAU CÙNG (tránh bị BG che click)
int g_pct_card_x = 0;
int g_pct_card_y = 0;
int g_pct_card_w = 0;
int g_pct_card_h = 0;

//+------------------------------------------------------------------+
//| Load / save state                                                |
//+------------------------------------------------------------------+
string BuildStateKey()
{
   string login_txt = StringFormat("%I64d", (long)AccountInfoInteger(ACCOUNT_LOGIN));
   return g_prefix + "OFFSET_" + login_txt + "_" + _Symbol + "_" + IntegerToString((int)_Period);
}

string BuildPercentStateKey()
{
   string login_txt = StringFormat("%I64d", (long)AccountInfoInteger(ACCOUNT_LOGIN));
   return g_prefix + "DAILY_PCT_" + login_txt;
}

string BuildInputSeenKey()
{
   string login_txt = StringFormat("%I64d", (long)AccountInfoInteger(ACCOUNT_LOGIN));
   return g_prefix + "INPUT_PCT_" + login_txt;
}

void LoadState()
{
   g_state_key      = BuildStateKey();
   g_pct_state_key  = BuildPercentStateKey();
   g_input_seen_key = BuildInputSeenKey();

   if(GlobalVariableCheck(g_state_key))
      g_month_offset = (int)GlobalVariableGet(g_state_key);
   else
      g_month_offset = 0;

   // Ưu tiên: nếu input trong Properties đổi so với lần trước -> input thắng.
   // Nếu input không đổi -> dùng giá trị đã chỉnh trên chart (+/- hoặc gõ).
   bool has_saved_pct   = GlobalVariableCheck(g_pct_state_key);
   bool has_seen_input  = GlobalVariableCheck(g_input_seen_key);
   double last_input    = has_seen_input ? GlobalVariableGet(g_input_seen_key) : InpDailyTargetPercent;

   bool input_changed = (!has_seen_input) ||
                        (MathAbs(InpDailyTargetPercent - last_input) > 0.0001);

   if(input_changed || !has_saved_pct)
      g_daily_target_percent = InpDailyTargetPercent;
   else
      g_daily_target_percent = GlobalVariableGet(g_pct_state_key);

   if(g_daily_target_percent < 0.0)
      g_daily_target_percent = 0.0;

   // Ghi nhớ input hiện tại + giá trị đang dùng
   GlobalVariableSet(g_input_seen_key, InpDailyTargetPercent);
   GlobalVariableSet(g_pct_state_key, g_daily_target_percent);
}

void SaveState()
{
   if(StringLen(g_state_key) == 0)
      g_state_key = BuildStateKey();
   if(StringLen(g_pct_state_key) == 0)
      g_pct_state_key = BuildPercentStateKey();

   GlobalVariableSet(g_state_key, (double)g_month_offset);
   GlobalVariableSet(g_pct_state_key, g_daily_target_percent);
}

void SavePercentState()
{
   if(StringLen(g_pct_state_key) == 0)
      g_pct_state_key = BuildPercentStateKey();
   GlobalVariableSet(g_pct_state_key, g_daily_target_percent);
}

// Áp dụng giá trị vừa gõ trong ô %
bool ApplyPercentFromEdit()
{
   if(ObjectFind(0, g_pct_edit_name) < 0)
      return false;

   string text = ObjectGetString(0, g_pct_edit_name, OBJPROP_TEXT);
   double parsed = g_daily_target_percent;
   if(!ParsePercentText(text, parsed))
   {
      // Sai format → khôi phục text cũ
      ObjectSetString(0, g_pct_edit_name, OBJPROP_TEXT, StringFormat("%.1f", g_daily_target_percent));
      return false;
   }

   g_daily_target_percent = parsed;
   SavePercentState();
   ObjectSetString(0, g_pct_edit_name, OBJPROP_TEXT, StringFormat("%.1f", g_daily_target_percent));
   return true;
}

//+------------------------------------------------------------------+
//| Filters / account info                                           |
//+------------------------------------------------------------------+
void ResolveFilters()
{
   g_filter_symbol = Trim(InpSymbolFilter);
   if(InpUseSymbolFilter)
   {
      if(StringLen(g_filter_symbol) == 0)
         g_filter_symbol = _Symbol;
      g_filter_symbol = Upper(g_filter_symbol);
   }

   g_scope_label = ScopeText();
   g_currency    = AccountInfoString(ACCOUNT_CURRENCY);

   g_account_balance = AccountInfoDouble(ACCOUNT_BALANCE);
   g_equity          = AccountInfoDouble(ACCOUNT_EQUITY);
   g_floating        = g_equity - g_account_balance;

   if(InpUseFixedBalance)
      g_balance = InpFixedBalance;
   else
      g_balance = g_account_balance;

   if(g_balance < 0.0)
      g_balance = 0.0;

   g_daily_target_money = g_balance * (g_daily_target_percent / 100.0);
}

//+------------------------------------------------------------------+
//| Build monthly statistics                                         |
//+------------------------------------------------------------------+
void ResetStats()
{
   for(int i = 0; i < 32; i++)
      g_day_net[i] = 0.0;

   g_month_realized  = 0.0;
   g_days_hit_target = 0;
   g_days_traded     = 0;
   g_best_day        = 0.0;
   g_best_day_idx    = 0;
   g_worst_day       = 0.0;
   g_worst_day_idx   = 0;
   g_history_note    = "";
}

bool BuildStats()
{
   ResetStats();

   datetime month_start = SelectedMonthStart();
   MqlDateTime ms;
   TimeToStruct(month_start, ms);
   g_selected_year  = ms.year;
   g_selected_month = ms.mon;
   g_days_in_month  = DaysInMonth(ms.year, ms.mon);

   int next_year = ms.year;
   int next_month = ms.mon + 1;
   if(next_month > 12)
   {
      next_month = 1;
      next_year++;
   }
   datetime month_end = MonthStartFromYearMonth(next_year, next_month);

   datetime now = TimeCurrent();
   bool history_ok = HistorySelect(0, now + 60);
   if(!history_ok)
      g_history_note = "HistorySelect failed: " + IntegerToString(GetLastError());

   int total_deals = history_ok ? (int)HistoryDealsTotal() : 0;

   for(int i = 0; i < total_deals; i++)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;

      long deal_type = HistoryDealGetInteger(ticket, DEAL_TYPE);
      if(deal_type != DEAL_TYPE_BUY && deal_type != DEAL_TYPE_SELL)
         continue;

      string symbol = HistoryDealGetString(ticket, DEAL_SYMBOL);
      long magic    = HistoryDealGetInteger(ticket, DEAL_MAGIC);
      if(!MatchFilters(symbol, magic))
         continue;

      datetime t = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      if(t < month_start || t >= month_end)
         continue;

      double cash = HistoryDealGetDouble(ticket, DEAL_PROFIT)
                  + HistoryDealGetDouble(ticket, DEAL_COMMISSION)
                  + HistoryDealGetDouble(ticket, DEAL_SWAP);

      MqlDateTime d;
      TimeToStruct(t, d);
      if(d.day >= 1 && d.day <= g_days_in_month)
         g_day_net[d.day] += cash;
   }

   for(int d = 1; d <= g_days_in_month; d++)
   {
      double day_net = g_day_net[d];
      g_month_realized += day_net;

      if(MathAbs(day_net) > InpBreakevenEpsilon)
         g_days_traded++;

      if(day_net >= g_daily_target_money - InpBreakevenEpsilon &&
         MathAbs(day_net) > InpBreakevenEpsilon)
         g_days_hit_target++;

      if(day_net > g_best_day || d == 1)
      {
         g_best_day = day_net;
         g_best_day_idx = d;
      }
      if(day_net < g_worst_day || d == 1)
      {
         g_worst_day = day_net;
         g_worst_day_idx = d;
      }
   }

   return history_ok;
}

//+------------------------------------------------------------------+
//| Draw helpers                                                     |
//+------------------------------------------------------------------+
void DrawCard(
   const string key,
   const int x,
   const int y,
   const int w,
   const int h,
   const string title,
   const string value,
   const color bg,
   const color border,
   const color value_color,
   const color title_color = C'166,176,196'
)
{
   CreateRectLabel(key + "_BG", x, y, w, h, bg, border, BORDER_FLAT, 1);
   CreateLabel(key + "_T", x + 12, y + 10, title, title_color, 8, InpFontText, ANCHOR_LEFT_UPPER, 2, false);
   CreateLabel(key + "_V", x + 12, y + 32, value, value_color, 13, InpFontTitle, ANCHOR_LEFT_UPPER, 2, false);
}

// Card % — chỉ vẽ khung; ô edit + nút +/- tạo SAU CÙNG trong RenderDashboard
void DrawPercentCard(const int x, const int y, const int w, const int h)
{
   g_pct_card_x = x;
   g_pct_card_y = y;
   g_pct_card_w = w;
   g_pct_card_h = h;

   CreateRectLabel(g_prefix + "DPCT_BG", x, y, w, h, CLR_TEAL_BG, CLR_TEAL, BORDER_FLAT, 1, false);
   CreateLabel(
      g_prefix + "DPCT_T",
      x + 12, y + 8,
      StringFormat("Daily %% Target  (buttons +/- %.1f)", InpPercentStep),
      CLR_MUTED, 8, InpFontText, ANCHOR_LEFT_UPPER, 2, false
   );
}

// Đặt nút - [số%] + lên trên cùng (gọi cuối RenderDashboard)
void PlacePercentControls()
{
   int x = g_pct_card_x;
   int y = g_pct_card_y;
   int w = g_pct_card_w;

   int btn_w = 34;
   int btn_h = 30;
   int ctrl_y = y + 34;

   int minus_x = x + 12;
   int val_x   = minus_x + btn_w + 6;
   int val_w   = MathMax(60, w - (btn_w * 2) - 12 - 6 - 6 - 12);
   int plus_x  = val_x + val_w + 6;

   // Nút giảm
   CreateButton(
      g_prefix + "PCT_MINUS",
      minus_x, ctrl_y, btn_w, btn_h,
      "-", CLR_PANEL_3, CLR_TEXT, CLR_TEAL, 110
   );

   // Ô hiển thị giá trị hiện tại (đồng thời là ô EDIT để gõ trực tiếp)
   if(!g_editing_percent)
      RecreatePercentEdit(val_x, ctrl_y, val_w, btn_h);
   else if(ObjectFind(0, g_pct_edit_name) >= 0)
   {
      ObjectSetInteger(0, g_pct_edit_name, OBJPROP_XDISTANCE, val_x);
      ObjectSetInteger(0, g_pct_edit_name, OBJPROP_YDISTANCE, ctrl_y);
      ObjectSetInteger(0, g_pct_edit_name, OBJPROP_XSIZE, val_w);
      ObjectSetInteger(0, g_pct_edit_name, OBJPROP_YSIZE, btn_h);
   }

   // Nút tăng
   CreateButton(
      g_prefix + "PCT_PLUS",
      plus_x, ctrl_y, btn_w, btn_h,
      "+", CLR_PANEL_3, CLR_TEXT, CLR_TEAL, 110
   );
}

// Text ô edit khác giá trị đang lưu → user đang gõ dở
bool IsPercentEditDirty()
{
   if(ObjectFind(0, g_pct_edit_name) < 0)
      return false;

   string t = ObjectGetString(0, g_pct_edit_name, OBJPROP_TEXT);
   StringTrimLeft(t);
   StringTrimRight(t);
   StringReplace(t, "%", "");
   StringReplace(t, " ", "");

   string canonical = StringFormat("%.1f", g_daily_target_percent);
   if(t == canonical)
      return false;

   // Cho phép "5" == "5.0"
   double parsed = 0.0;
   if(ParsePercentText(t, parsed))
   {
      if(MathAbs(parsed - g_daily_target_percent) < 0.0001)
         return false;
   }

   return (StringLen(t) > 0);
}

void DrawWeekdayHeader(const int x, const int y, const int cell_w, const int header_h)
{
   string days[7] = {"Sun","Mon","Tue","Wed","Thu","Fri","Sat"};
   int gap = 2;
   for(int i = 0; i < 7; i++)
   {
      int xx = x + i * (cell_w + gap);
      CreateRectLabel(g_prefix + "WD_BG_" + IntegerToString(i), xx, y, cell_w, header_h, CLR_PANEL_2, CLR_BORDER_DIM, BORDER_FLAT, 1);
      CreateLabel(
         g_prefix + "WD_TXT_" + IntegerToString(i),
         xx + cell_w / 2,
         y + 4,
         days[i],
         CLR_TEXT,
         9,
         InpFontText,
         ANCHOR_CENTER,
         2,
         false
      );
   }
}

void DrawCalendar(
   const int x,
   const int y,
   const int cell_w,
   const int cell_h,
   const int start_weekday,
   const int days_in_month
)
{
   int gap = 2;

   for(int day = 1; day <= 42; day++)
   {
      int idx = day - 1;
      int row = idx / 7;
      int col = idx % 7;
      int xx = x + col * (cell_w + gap);
      int yy = y + row * (cell_h + gap);

      int actual_day = idx - start_weekday + 1;
      bool in_month = (actual_day >= 1 && actual_day <= days_in_month);

      color bg = CLR_PANEL;
      color border = CLR_BORDER_DIM;

      if(in_month)
      {
         double pnl = g_day_net[actual_day];
         double pct = DayPercentOnBalance(pnl);

         if(pnl >= g_daily_target_money - InpBreakevenEpsilon &&
            MathAbs(pnl) > InpBreakevenEpsilon)
         {
            bg = CLR_GREEN_BG;
            border = CLR_GREEN;
         }
         else if(pnl < -InpBreakevenEpsilon)
         {
            bg = CLR_RED_BG;
            border = CLR_RED;
         }
         else if(MathAbs(pnl) > InpBreakevenEpsilon)
         {
            bg = CLR_AMBER_BG;
            border = CLR_AMBER;
         }
         else
         {
            bg = CLR_NEUTRAL_BG;
            border = CLR_BORDER;
         }

         MqlDateTime today_dt;
         TimeToStruct(TimeCurrent(), today_dt);
         if(today_dt.year == g_selected_year &&
            today_dt.mon == g_selected_month &&
            today_dt.day == actual_day)
         {
            border = CLR_BLUE;
         }

         CreateRectLabel(g_prefix + "DAY_BG_" + IntegerToString(day), xx, yy, cell_w, cell_h, bg, border, BORDER_FLAT, 1);

         CreateLabel(
            g_prefix + "DAY_NUM_" + IntegerToString(day),
            xx + 6, yy + 4,
            IntegerToString(actual_day),
            CLR_TEXT, 9, InpFontText, ANCHOR_LEFT_UPPER, 2, false
         );

         CreateLabel(
            g_prefix + "DAY_NEED_" + IntegerToString(day),
            xx + 6, yy + 22,
            "Need " + FormatMoneyUnsigned(g_daily_target_money),
            CLR_MUTED, 8, InpFontMono, ANCHOR_LEFT_UPPER, 2, false
         );

         color pnl_color = CLR_MUTED;
         if(pnl > InpBreakevenEpsilon)
            pnl_color = CLR_GREEN;
   else if(pnl < -InpBreakevenEpsilon)
      pnl_color = CLR_RED;

         CreateLabel(
            g_prefix + "DAY_PNL_" + IntegerToString(day),
            xx + 6, yy + 38,
            "Got  " + FormatMoneySigned(pnl),
            pnl_color, 9, InpFontMono, ANCHOR_LEFT_UPPER, 2, false
         );

         color pct_color = CLR_MUTED;
         if(pct >= g_daily_target_percent - 0.01)
            pct_color = CLR_GREEN;
         else if(pct < -0.01)
            pct_color = CLR_RED;
         else if(MathAbs(pct) > 0.01)
            pct_color = CLR_AMBER;

         CreateLabel(
            g_prefix + "DAY_PCT_" + IntegerToString(day),
            xx + 6, yy + 54,
            FormatPercent(pct, 2) + " / bal",
            pct_color, 9, InpFontMono, ANCHOR_LEFT_UPPER, 2, false
         );
      }
      else
      {
         CreateRectLabel(g_prefix + "DAY_BG_" + IntegerToString(day), xx, yy, cell_w, cell_h, bg, border, BORDER_FLAT, 1);
      }
   }
}

//+------------------------------------------------------------------+
//| Main render                                                      |
//+------------------------------------------------------------------+
void RenderDashboard()
{
   if(g_rendering)
      return;

   // Đang gõ ô % → không redraw để tránh mất focus / đè text
   if(g_editing_percent || IsPercentEditDirty())
      return;

   g_rendering = true;
   do
   {
      ResolveFilters();
      bool history_ok = BuildStats();

      int chart_w = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS, 0);
      int chart_h = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
      if(chart_w < 300) chart_w = 1200;
      if(chart_h < 300) chart_h = 800;

      // Giữ ô edit khi đang gõ; còn lại xóa hết rồi tạo lại
      if(g_editing_percent)
         DeleteObjectsByPrefix(g_prefix, g_pct_edit_name);
      else
         DeleteObjectsByPrefix(g_prefix);

      CreateRectLabel(g_prefix + "ROOT_BG", 0, 0, chart_w, chart_h, CLR_BG, CLR_BORDER_DIM, BORDER_FLAT, 0, false);

      string month_caption = MonthName(g_selected_month) + " " + IntegerToString(g_selected_year);
      IndicatorSetString(INDICATOR_SHORTNAME, "Daily Target Dashboard - " + month_caption);

      CreateLabel(g_prefix + "TITLE", 14, 10, "Daily Profit Target Dashboard", CLR_TEXT, 13, InpFontTitle, ANCHOR_LEFT_UPPER, 2, false);
      CreateLabel(g_prefix + "MONTH", chart_w / 2 - 90, 10, month_caption, CLR_AMBER, 13, InpFontTitle, ANCHOR_LEFT_UPPER, 2, false);
      CreateButton(g_prefix + "PREV", chart_w / 2 - 140, 7, 28, 24, "<", CLR_PANEL_3, CLR_TEXT, CLR_BORDER);
      CreateButton(g_prefix + "NEXT", chart_w / 2 + 112, 7, 28, 24, ">", CLR_PANEL_3, CLR_TEXT, CLR_BORDER);
      CreateButton(g_prefix + "TODAY", chart_w - 84, 7, 70, 24, "TODAY", CLR_AMBER_BG, CLR_TEXT, CLR_AMBER);

      string login_txt = StringFormat("%I64d", (long)AccountInfoInteger(ACCOUNT_LOGIN));
      string bal_src = InpUseFixedBalance ? "Fixed Balance" : "Account Balance";
      string info_line = "Account " + login_txt + " | Scope: " + g_scope_label + " | % base: " + bal_src;
      CreateLabel(g_prefix + "INFO", 14, 32, info_line, CLR_MUTED, 9, InpFontText, ANCHOR_LEFT_UPPER, 2, false);

      int margin = 14;
      int cards_y = 54;
      int card_h = 78;
      int card_gap = 8;
      int card_w = (chart_w - margin * 2 - card_gap * 4) / 5;
      if(card_w < 130)
         card_w = 130;

      int x0 = margin;

      DrawCard(
         g_prefix + "BAL",
         x0 + (card_w + card_gap) * 0, cards_y, card_w, card_h,
         "Balance",
         FormatMoneyUnsigned(g_balance),
         CLR_PANEL_2, CLR_BORDER, CLR_TEXT
      );

      // Ô % chỉnh trực tiếp trên chart
      DrawPercentCard(x0 + (card_w + card_gap) * 1, cards_y, card_w, card_h);

      DrawCard(
         g_prefix + "NEED",
         x0 + (card_w + card_gap) * 2, cards_y, card_w, card_h,
         "Min Profit / Day",
         FormatMoneyUnsigned(g_daily_target_money),
         CLR_AMBER_BG, CLR_AMBER, CLR_AMBER
      );

      color mtd_bg = (g_month_realized >= 0.0 ? CLR_GREEN_BG : CLR_RED_BG);
      color mtd_bd = (g_month_realized >= 0.0 ? CLR_GREEN : CLR_RED);
      DrawCard(
         g_prefix + "MTD",
         x0 + (card_w + card_gap) * 3, cards_y, card_w, card_h,
         "MTD Realized",
         FormatMoneySigned(g_month_realized),
         mtd_bg, mtd_bd, mtd_bd
      );

      string hit_txt = StringFormat("%d / %d", g_days_hit_target, g_days_traded);
      DrawCard(
         g_prefix + "HIT",
         x0 + (card_w + card_gap) * 4, cards_y, card_w, card_h,
         "Days Hit Target",
         hit_txt,
         CLR_PANEL_2, CLR_BORDER, CLR_TEXT
      );

      string formula = StringFormat(
         "Cong thuc: Min/Day = Balance x Daily%%  |  vd: %s x %.1f%% = %s  |  Click o Daily %% de sua truc tiep, Enter de ap dung",
         FormatMoneyUnsigned(g_balance),
         g_daily_target_percent,
         FormatMoneyUnsigned(g_daily_target_money)
      );
      CreateLabel(g_prefix + "FORMULA", margin, cards_y + card_h + 6, formula, CLR_MUTED, 8, InpFontText, ANCHOR_LEFT_UPPER, 2, false);

      int cal_x = margin;
      int cal_y = cards_y + card_h + 28;
      int weekday_h = 22;
      int grid_gap = 2;
      int cell_w = (chart_w - margin * 2 - grid_gap * 6) / 7;
      int grid_h = chart_h - cal_y - 54 - 14;
      int cell_h = (grid_h - weekday_h - grid_gap * 5) / 6;
      if(cell_h < 72)
         cell_h = 72;

      DrawWeekdayHeader(cal_x, cal_y, cell_w, weekday_h);

      MqlDateTime first_dt;
      TimeToStruct(MonthStartFromYearMonth(g_selected_year, g_selected_month), first_dt);
      int start_weekday = first_dt.day_of_week;
      DrawCalendar(cal_x, cal_y + weekday_h + 4, cell_w, cell_h, start_weekday, g_days_in_month);

      int footer_y = chart_h - 44;
      CreateRectLabel(g_prefix + "FOOT_BG", 14, footer_y, chart_w - 28, 34, CLR_PANEL_2, CLR_BORDER, BORDER_FLAT, 1);

      double month_pct = DayPercentOnBalance(g_month_realized);
      string best_day_txt = (g_best_day_idx > 0
         ? StringFormat("%02d %s (%s)", g_best_day_idx, FormatMoneySigned(g_best_day), FormatPercent(DayPercentOnBalance(g_best_day), 2))
         : "n/a");
      string worst_day_txt = (g_worst_day_idx > 0
         ? StringFormat("%02d %s (%s)", g_worst_day_idx, FormatMoneySigned(g_worst_day), FormatPercent(DayPercentOnBalance(g_worst_day), 2))
         : "n/a");

      string footer_main = StringFormat(
         "MTD: %s (%s bal) | Target: %.1f%%/day | Hit: %d/%d days | Best: %s | Worst: %s",
         FormatMoneySigned(g_month_realized),
         FormatPercent(month_pct, 2),
         g_daily_target_percent,
         g_days_hit_target,
         g_days_traded,
         best_day_txt,
         worst_day_txt
      );

      string footer_sub = StringFormat(
         "Legend: Green=hit target | Amber=under target | Red=loss | Blue border=today | Sua Daily %% tren o (Enter de ap dung)%s",
         (history_ok ? "" : " | " + g_history_note)
      );

      CreateLabel(g_prefix + "FOOT1", 24, footer_y + 5, footer_main, CLR_TEXT, 9, InpFontText, ANCHOR_LEFT_UPPER, 2, false);
      CreateLabel(g_prefix + "FOOT2", 24, footer_y + 18, footer_sub, (history_ok ? CLR_MUTED : CLR_RED), 8, InpFontText, ANCHOR_LEFT_UPPER, 2, false);

      // Tạo ô % + nút +/- SAU CÙNG để nhận click (không bị BG che)
      PlacePercentControls();

      ChartRedraw(0);
   }
   while(false);

   g_rendering = false;
}

//+------------------------------------------------------------------+
//| Event handlers                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   LoadState();
   ResolveFilters();
   IndicatorSetString(INDICATOR_SHORTNAME, "Daily Profit Target Dashboard");
   // Cho phép nhận sự kiện object (click / edit)
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, false);
   ChartSetInteger(0, CHART_KEYBOARD_CONTROL, true);
   EventSetTimer(InpTimerSeconds > 0 ? InpTimerSeconds : 1);
   RenderDashboard();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   SaveState();
   EventKillTimer();
   DeleteObjectsByPrefix(g_prefix); // xóa cả ô edit
   ChartRedraw(0);
}

void OnTimer()
{
   RenderDashboard();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_CHART_CHANGE)
   {
      if(!g_editing_percent && !IsPercentEditDirty())
         RenderDashboard();
      return;
   }

   // Một số bản MT5/Wine không phát CHARTEVENT_OBJECT_ENDEDIT khi người dùng
   // chuyển thẳng từ ô nhập sang một nút. Commit trước để nút tháng không bị
   // trạng thái đang gõ khóa render và để giá trị mới không bị mất.
   if(id == CHARTEVENT_OBJECT_CLICK && sparam != g_pct_edit_name)
   {
      if(g_editing_percent || IsPercentEditDirty())
         ApplyPercentFromEdit();
      g_editing_percent = false;
   }

   // Bắt đầu chỉnh ô %
   if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_pct_edit_name)
   {
      g_editing_percent = true;
      return;
   }

   // Nút - / + : chỉnh % ngay, không cần gõ
   if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_prefix + "PCT_MINUS")
   {
      g_editing_percent = false;
      double step = (InpPercentStep > 0.0 ? InpPercentStep : 0.5);
      AdjustDailyPercent(-step);
      RenderDashboard();
      return;
   }

   if(id == CHARTEVENT_OBJECT_CLICK && sparam == g_prefix + "PCT_PLUS")
   {
      g_editing_percent = false;
      double step = (InpPercentStep > 0.0 ? InpPercentStep : 0.5);
      AdjustDailyPercent(+step);
      RenderDashboard();
      return;
   }

   // Kết thúc chỉnh ô % (Enter / click ra ngoài)
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sparam == g_pct_edit_name)
   {
      g_editing_percent = false;
      ApplyPercentFromEdit();
      RenderDashboard();
      return;
   }

   if(id != CHARTEVENT_OBJECT_CLICK)
      return;

   if(sparam == g_prefix + "PREV")
   {
      g_month_offset--;
      SaveState();
      RenderDashboard();
      return;
   }

   if(sparam == g_prefix + "NEXT")
   {
      g_month_offset++;
      SaveState();
      RenderDashboard();
      return;
   }

   if(sparam == g_prefix + "TODAY")
   {
      g_month_offset = 0;
      SaveState();
      RenderDashboard();
      return;
   }
}

int OnCalculate(
   const int rates_total,
   const int prev_calculated,
   const datetime &time[],
   const double &open[],
   const double &high[],
   const double &low[],
   const double &close[],
   const long &tick_volume[],
   const long &volume[],
   const int &spread[]
)
{
   return rates_total;
}
//+------------------------------------------------------------------+
