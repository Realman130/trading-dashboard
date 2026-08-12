import type { Account, AccountSettings, BalanceSnapshot, Deal } from "./types";

const ACCOUNT_ID = "demo-account-001";

/** Demo gần với screenshot August 2026 từ Monthly_PnL_Dashboard.mq5 */
export const DEMO_ACCOUNT: Account = {
  id: ACCOUNT_ID,
  login: "88001234",
  name: "Trading Journey Demo",
  currency: "USC",
  balance: 60655.08,
  equity: 60655.08,
  floating: 0,
  broker: "Demo Broker",
  server_name: "Demo-Server",
  last_sync_at: new Date().toISOString(),
};

export const DEMO_SETTINGS: AccountSettings = {
  account_id: ACCOUNT_ID,
  daily_target_percent: 5.0,
  percent_step: 0.5,
  use_fixed_balance: false,
  fixed_balance: 500,
  breakeven_epsilon: 0.01,
};

function deal(
  ticket: number,
  day: number,
  hour: number,
  net: number,
  symbol = "XAUUSD",
  entry: Deal["entry_type"] = "out"
): Deal {
  const profit = net * 0.92;
  const commission = net * -0.04;
  const swap = net - profit - commission;
  return {
    id: `demo-deal-${ticket}`,
    account_id: ACCOUNT_ID,
    ticket,
    position_id: ticket,
    symbol,
    magic: 1001,
    deal_type: net >= 0 ? "buy" : "sell",
    entry_type: entry,
    volume: 0.1,
    price: 2400 + (day % 10),
    profit,
    commission,
    swap,
    net_pnl: net,
    closed_at: new Date(Date.UTC(2026, 7, day, hour, 15, 0)).toISOString(),
    comment: "demo",
  };
}

/** Các ngày giao dịch tháng 8/2026 — khớp vibe dashboard MT5 */
export const DEMO_DEALS: Deal[] = [
  deal(10001, 3, 8, 321.4),
  deal(10002, 3, 14, -12.1),
  deal(10003, 4, 10, 890.2),
  deal(10004, 4, 16, 410.5),
  deal(10005, 5, 9, 4120.0),
  deal(10006, 5, 15, 4550.8),
  deal(10007, 6, 11, 180.0),
  deal(10008, 6, 17, -95.5),
  deal(10009, 7, 9, -2100.0),
  deal(10010, 7, 13, -1435.6),
  deal(10011, 8, 10, 620.0),
  deal(10012, 8, 15, 280.4),
  deal(10013, 10, 8, -3200.0),
  deal(10014, 10, 14, -1735.2),
  deal(10015, 11, 12, 1540.0),
  deal(10016, 11, 18, 760.3),
  // entry deals (không tính winrate)
  {
    ...deal(10017, 11, 7, 0, "XAUUSD", "in"),
    profit: 0,
    commission: 0,
    swap: 0,
    net_pnl: 0,
  },
];

export function buildDemoSnapshots(
  currentBalance: number
): BalanceSnapshot[] {
  const points: BalanceSnapshot[] = [];
  let bal = currentBalance - 8000;
  const start = new Date(Date.UTC(2026, 6, 15, 0, 0, 0));

  for (let i = 0; i < 45; i++) {
    const t = new Date(start.getTime() + i * 24 * 3600 * 1000);
    const wave = Math.sin(i / 4) * 420 + (i % 3 === 0 ? 180 : -40);
    bal = Math.max(38000, bal + wave);
    if (i === 44) bal = currentBalance;
    points.push({
      id: `snap-${i}`,
      account_id: ACCOUNT_ID,
      balance: Math.round(bal * 100) / 100,
      equity: Math.round((bal + (i % 5 === 0 ? 120 : -60)) * 100) / 100,
      captured_at: t.toISOString(),
    });
  }
  return points;
}
