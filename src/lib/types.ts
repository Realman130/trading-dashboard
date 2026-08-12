export type DealType =
  | "buy"
  | "sell"
  | "balance"
  | "credit"
  | "charge"
  | "correction"
  | "bonus"
  | "commission"
  | "other";

export type EntryType = "in" | "out" | "inout" | "out_by";

export interface Account {
  id: string;
  login: string;
  name: string | null;
  currency: string;
  balance: number;
  equity: number;
  floating: number;
  broker: string | null;
  server_name: string | null;
  last_sync_at: string | null;
}

export interface AccountSettings {
  account_id: string;
  daily_target_percent: number;
  percent_step: number;
  use_fixed_balance: boolean;
  fixed_balance: number;
  breakeven_epsilon: number;
}

export interface Deal {
  id: string;
  account_id: string;
  ticket: number;
  position_id: number | null;
  symbol: string;
  magic: number;
  deal_type: DealType;
  entry_type: EntryType;
  volume: number;
  price: number;
  profit: number;
  commission: number;
  swap: number;
  net_pnl: number;
  closed_at: string;
  comment: string | null;
}

export interface BalanceSnapshot {
  id: string;
  account_id: string;
  balance: number;
  equity: number;
  captured_at: string;
}

export type DayStatus = "hit" | "under" | "loss" | "flat" | "empty";

export interface DayCell {
  day: number;
  date: string;
  need: number;
  got: number;
  pctOnBalance: number;
  trades: number;
  wins: number;
  losses: number;
  status: DayStatus;
  isToday: boolean;
}

export interface MonthStats {
  year: number;
  month: number; // 1-12
  daysInMonth: number;
  days: DayCell[];
  monthRealized: number;
  monthPctOnBalance: number;
  daysHitTarget: number;
  daysTraded: number;
  bestDay: { day: number; pnl: number; pct: number } | null;
  worstDay: { day: number; pnl: number; pct: number } | null;
  wins: number;
  losses: number;
  breakeven: number;
  winrate: number;
  profitFactor: number;
  avgWin: number;
  avgLoss: number;
  expectancy: number;
}

export interface DashboardPayload {
  mode: "demo" | "live";
  account: Account;
  settings: AccountSettings;
  effectiveBalance: number;
  dailyTargetMoney: number;
  month: MonthStats;
  balanceSeries: { t: string; balance: number; equity: number }[];
  recentDeals: Deal[];
  syncedAt: string | null;
}

export interface IngestDealInput {
  ticket: number;
  position_id?: number;
  symbol: string;
  magic?: number;
  deal_type: DealType;
  entry_type?: EntryType;
  volume?: number;
  price?: number;
  profit: number;
  commission?: number;
  swap?: number;
  closed_at: string;
  comment?: string;
}

export interface IngestSnapshotInput {
  balance: number;
  equity?: number;
  captured_at: string;
}

export interface IngestPayload {
  login: string;
  name?: string;
  currency?: string;
  balance: number;
  equity?: number;
  broker?: string;
  server_name?: string;
  deals?: IngestDealInput[];
  /** Daily (or denser) equity curve from MT5 — preferred for Balance Growth chart */
  curve?: IngestSnapshotInput[];
  snapshot?: boolean;
}
