# Trading Journey Premium Dashboard

Dashboard giao dịch premium trên **Next.js + Supabase + Vercel**, port logic từ [`Monthly_PnL_Dashboard.mq5`](https://github.com):

- Quét **order/deal đóng** → tổng kết PnL theo ngày (calendar heatmap)
- **Balance** + **Daily % Target** chỉnh trực tiếp (+/− / gõ)
- **Winrate tháng**, profit factor, expectancy
- **Chart tăng trưởng balance** (Supabase Realtime)

## Chạy local (Demo — không cần Supabase)

```bash
cd trading-journey-dashboard
npm install
npm run dev
```

Mở [http://localhost:3000](http://localhost:3000). Demo dùng data tháng **August 2026** gần với dashboard MT5 của bạn.

## Kết nối Supabase

1. Tạo project trên [supabase.com](https://supabase.com)
2. SQL Editor → chạy file `supabase/migrations/001_init.sql`
3. Copy `.env.example` → `.env.local` và điền:

```env
NEXT_PUBLIC_SUPABASE_URL=...
NEXT_PUBLIC_SUPABASE_ANON_KEY=...
SUPABASE_SERVICE_ROLE_KEY=...
INGEST_API_KEY=một-chuỗi-bí-mật-dài
```

4. `npm run dev` lại — khi có account trong DB, dashboard chuyển **Live** + Realtime.

## Deploy Vercel

```bash
npx vercel
```

Thêm cùng các biến môi trường trên Vercel Project Settings → Environment Variables.

## Sync từ MetaTrader 5

1. Copy `mt5/TradingJourneySync.mq5` vào thư mục `MQL5/Experts`
2. Compile trong MetaEditor
3. **Tools → Options → Expert Advisors → Allow WebRequest for listed URL**  
   thêm domain Vercel của bạn (ví dụ `https://your-app.vercel.app`)
4. Attach EA lên chart, set:

| Input | Giá trị |
|-------|---------|
| `InpApiBaseUrl` | `https://your-app.vercel.app` |
| `InpApiKey` | trùng `INGEST_API_KEY` |
| `InpSyncSeconds` | `30` |

EA mỗi chu kỳ:

1. `HistorySelect` + quét deals BUY/SELL
2. POST `/api/ingest` (balance, equity, deals)
3. Server upsert → calendar / winrate / balance chart cập nhật realtime

## Công thức (giống MQ5)

```
MinProfit/Day = Balance × (DailyTargetPercent / 100)
```

| Màu ngày | Điều kiện |
|----------|-----------|
| Green | `Got >= Min/Day` |
| Amber | lãi nhưng dưới target |
| Red | lỗ |
| Blue ring | hôm nay |

## API

- `GET /api/dashboard?year=2026&month=8`
- `POST /api/ingest` — header `x-api-key`
- `PATCH /api/settings` — `{ "daily_target_percent": 5.0, "login": "..." }`

## Cấu trúc

```
src/app          — Next.js App Router + API
src/components   — Calendar, chart, winrate, target control
src/lib          — stats (port từ MQ5), demo data, supabase
mt5/             — EA sync WebRequest
supabase/        — SQL schema + realtime
```
