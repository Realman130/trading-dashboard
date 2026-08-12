//+------------------------------------------------------------------+
//| TradingJourneySync.mq5                                           |
//| Đồng bộ History Deals + Balance curve lên dashboard (Vercel)     |
//+------------------------------------------------------------------+
#property copyright "Trading Journey"
#property version   "1.10"
#property strict

input string InpApiBaseUrl   = "https://trading-journey-dashboard.vercel.app";
input string InpApiKey       = "a19d2820a2f9097a46cd838a148873f5f60bd36363d67e04";
input int    InpSyncSeconds  = 60;
input int    InpLookbackDays = 400;  // Quét lịch sử dài (tháng 7 trở đi)
input bool   InpSyncOnInit   = true;
input bool   InpIncludeBalanceDeals = true; // Deposit / transfer / credit

string g_endpoint = "";

int OnInit()
{
   g_endpoint = InpApiBaseUrl;
   StringTrimLeft(g_endpoint);
   StringTrimRight(g_endpoint);
   while(StringLen(g_endpoint) > 0 && StringGetCharacter(g_endpoint, StringLen(g_endpoint) - 1) == '/')
      g_endpoint = StringSubstr(g_endpoint, 0, StringLen(g_endpoint) - 1);
   g_endpoint += "/api/ingest";

   EventSetTimer(InpSyncSeconds > 10 ? InpSyncSeconds : 10);
   if(InpSyncOnInit)
      SyncNow();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) { EventKillTimer(); }
void OnTimer() { SyncNow(); }
void OnTick() {}

string JsonEscape(const string s)
{
   string out = s;
   StringReplace(out, "\\", "\\\\");
   StringReplace(out, "\"", "\\\"");
   StringReplace(out, "\n", "\\n");
   StringReplace(out, "\r", "");
   return out;
}

string DealTypeStr(const long deal_type)
{
   if(deal_type == DEAL_TYPE_BUY)        return "buy";
   if(deal_type == DEAL_TYPE_SELL)       return "sell";
   if(deal_type == DEAL_TYPE_BALANCE)    return "balance";
   if(deal_type == DEAL_TYPE_CREDIT)     return "credit";
   if(deal_type == DEAL_TYPE_CHARGE)     return "charge";
   if(deal_type == DEAL_TYPE_CORRECTION) return "correction";
   if(deal_type == DEAL_TYPE_BONUS)      return "bonus";
   if(deal_type == DEAL_TYPE_COMMISSION) return "commission";
   return "";
}

string EntryTypeStr(const long entry)
{
   if(entry == DEAL_ENTRY_IN)     return "in";
   if(entry == DEAL_ENTRY_OUT)    return "out";
   if(entry == DEAL_ENTRY_INOUT)  return "inout";
   if(entry == DEAL_ENTRY_OUT_BY) return "out_by";
   return "out";
}

string IsoTime(const datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return StringFormat("%04d-%02d-%02dT%02d:%02d:%02dZ",
                       dt.year, dt.mon, dt.day, dt.hour, dt.min, dt.sec);
}

bool SyncNow()
{
   datetime now = TimeCurrent();
   datetime from = now - (datetime)InpLookbackDays * 86400;
   if(!HistorySelect(from, now + 60))
   {
      Print("TradingJourneySync: HistorySelect failed ", GetLastError());
      return false;
   }

   string deals_json = "[";
   int added = 0;
   int total = (int)HistoryDealsTotal();

   // Xây curve end-of-day: chạy lại cashflow theo thời gian
   // Bắt đầu = balance hiện tại - tổng net trong cửa sổ lookback
   double window_net = 0.0;

   // Pass 1: tổng net
   for(int i = 0; i < total; i++)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;
      long deal_type = HistoryDealGetInteger(ticket, DEAL_TYPE);
      string type_str = DealTypeStr(deal_type);
      if(StringLen(type_str) == 0) continue;
      if(!InpIncludeBalanceDeals && type_str != "buy" && type_str != "sell")
         continue;
      datetime t = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      if(t < from) continue;
      window_net += HistoryDealGetDouble(ticket, DEAL_PROFIT)
                  + HistoryDealGetDouble(ticket, DEAL_COMMISSION)
                  + HistoryDealGetDouble(ticket, DEAL_SWAP);
   }

   double bal_cursor = AccountInfoDouble(ACCOUNT_BALANCE) - window_net;
   string curve_json = "[";
   int curve_n = 0;
   int last_day_key = -1;

   // Pass 2: deals + curve daily
   for(int i = 0; i < total; i++)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;

      long deal_type = HistoryDealGetInteger(ticket, DEAL_TYPE);
      string type_str = DealTypeStr(deal_type);
      if(StringLen(type_str) == 0) continue;
      if(!InpIncludeBalanceDeals && type_str != "buy" && type_str != "sell")
         continue;

      datetime t = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      if(t < from) continue;

      long entry = HistoryDealGetInteger(ticket, DEAL_ENTRY);
      string symbol = HistoryDealGetString(ticket, DEAL_SYMBOL);
      if(StringLen(symbol) == 0) symbol = "BALANCE";
      long magic = HistoryDealGetInteger(ticket, DEAL_MAGIC);
      long pos_id = HistoryDealGetInteger(ticket, DEAL_POSITION_ID);
      double volume = HistoryDealGetDouble(ticket, DEAL_VOLUME);
      double price = HistoryDealGetDouble(ticket, DEAL_PRICE);
      double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
      double commission = HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      double swap = HistoryDealGetDouble(ticket, DEAL_SWAP);
      string comment = HistoryDealGetString(ticket, DEAL_COMMENT);
      double net = profit + commission + swap;

      if(added > 0) deals_json += ",";
      deals_json += "{";
      deals_json += "\"ticket\":" + IntegerToString((long)ticket) + ",";
      deals_json += "\"position_id\":" + IntegerToString(pos_id) + ",";
      deals_json += "\"symbol\":\"" + JsonEscape(symbol) + "\",";
      deals_json += "\"magic\":" + IntegerToString(magic) + ",";
      deals_json += "\"deal_type\":\"" + type_str + "\",";
      deals_json += "\"entry_type\":\"" + EntryTypeStr(entry) + "\",";
      deals_json += "\"volume\":" + DoubleToString(volume, 4) + ",";
      deals_json += "\"price\":" + DoubleToString(price, 8) + ",";
      deals_json += "\"profit\":" + DoubleToString(profit, 4) + ",";
      deals_json += "\"commission\":" + DoubleToString(commission, 4) + ",";
      deals_json += "\"swap\":" + DoubleToString(swap, 4) + ",";
      deals_json += "\"closed_at\":\"" + IsoTime(t) + "\",";
      deals_json += "\"comment\":\"" + JsonEscape(comment) + "\"";
      deals_json += "}";
      added++;

      bal_cursor += net;
      MqlDateTime dt;
      TimeToStruct(t, dt);
      int day_key = dt.year * 10000 + dt.mon * 100 + dt.day;
      if(day_key != last_day_key)
      {
         if(curve_n > 0) curve_json += ",";
         curve_json += "{";
         curve_json += "\"balance\":" + DoubleToString(bal_cursor, 2) + ",";
         curve_json += "\"equity\":" + DoubleToString(bal_cursor, 2) + ",";
         curve_json += "\"captured_at\":\"" + IsoTime(t) + "\"";
         curve_json += "}";
         curve_n++;
         last_day_key = day_key;
      }
      else if(curve_n > 0)
      {
         // cập nhật điểm cuối cùng trong ngày — rebuild đơn giản: thêm điểm mới cùng ngày (server downsample)
         curve_json += ",{";
         curve_json += "\"balance\":" + DoubleToString(bal_cursor, 2) + ",";
         curve_json += "\"equity\":" + DoubleToString(bal_cursor, 2) + ",";
         curve_json += "\"captured_at\":\"" + IsoTime(t) + "\"";
         curve_json += "}";
         curve_n++;
      }
   }
   deals_json += "]";

   // Điểm hiện tại
   if(curve_n > 0) curve_json += ",";
   curve_json += "{";
   curve_json += "\"balance\":" + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + ",";
   curve_json += "\"equity\":" + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + ",";
   curve_json += "\"captured_at\":\"" + IsoTime(now) + "\"";
   curve_json += "}]";
   curve_n++;

   string login = IntegerToString((long)AccountInfoInteger(ACCOUNT_LOGIN));
   string currency = AccountInfoString(ACCOUNT_CURRENCY);
   string server = AccountInfoString(ACCOUNT_SERVER);
   string name = AccountInfoString(ACCOUNT_NAME);
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);

   string body = "{";
   body += "\"login\":\"" + JsonEscape(login) + "\",";
   body += "\"name\":\"" + JsonEscape(name) + "\",";
   body += "\"currency\":\"" + JsonEscape(currency) + "\",";
   body += "\"balance\":" + DoubleToString(balance, 2) + ",";
   body += "\"equity\":" + DoubleToString(equity, 2) + ",";
   body += "\"server_name\":\"" + JsonEscape(server) + "\",";
   body += "\"snapshot\":false,";
   body += "\"deals\":" + deals_json + ",";
   body += "\"curve\":" + curve_json;
   body += "}";

   char post[];
   char result[];
   string result_headers;
   StringToCharArray(body, post, 0, WHOLE_ARRAY, CP_UTF8);
   int post_len = ArraySize(post);
   if(post_len > 0) ArrayResize(post, post_len - 1);

   string headers = "Content-Type: application/json\r\n";
   headers += "x-api-key: " + InpApiKey + "\r\n";

   ResetLastError();
   int code = WebRequest("POST", g_endpoint, headers, 60000, post, result, result_headers);
   if(code == -1)
   {
      int err = GetLastError();
      Print("TradingJourneySync: WebRequest failed err=", err,
            " — Allow WebRequest: https://trading-journey-dashboard.vercel.app");
      return false;
   }

   string resp = CharArrayToString(result, 0, WHOLE_ARRAY, CP_UTF8);
   Print("TradingJourneySync: HTTP ", code, " deals=", added, " curve=", curve_n, " resp=", resp);
   return (code >= 200 && code < 300);
}
//+------------------------------------------------------------------+
