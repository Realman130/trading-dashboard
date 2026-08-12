import {
  DEMO_ACCOUNT,
  DEMO_DEALS,
  DEMO_SETTINGS,
  buildDemoSnapshots,
} from "./demo-data";
import {
  buildBalanceSeries,
  buildMonthStats,
  effectiveBalance,
} from "./stats";
import { createServiceClient, isSupabaseConfigured } from "./supabase";
import type {
  Account,
  AccountSettings,
  BalanceSnapshot,
  DashboardPayload,
  Deal,
} from "./types";

function mapDeal(row: Record<string, unknown>): Deal {
  return {
    id: String(row.id),
    account_id: String(row.account_id),
    ticket: Number(row.ticket),
    position_id: row.position_id == null ? null : Number(row.position_id),
    symbol: String(row.symbol),
    magic: Number(row.magic ?? 0),
    deal_type: row.deal_type as Deal["deal_type"],
    entry_type: (row.entry_type as Deal["entry_type"]) ?? "out",
    volume: Number(row.volume ?? 0),
    price: Number(row.price ?? 0),
    profit: Number(row.profit ?? 0),
    commission: Number(row.commission ?? 0),
    swap: Number(row.swap ?? 0),
    net_pnl: Number(
      row.net_pnl ??
        Number(row.profit ?? 0) +
          Number(row.commission ?? 0) +
          Number(row.swap ?? 0)
    ),
    closed_at: String(row.closed_at),
    comment: row.comment == null ? null : String(row.comment),
  };
}

function buildPayload(params: {
  mode: "demo" | "live";
  account: Account;
  settings: AccountSettings;
  deals: Deal[];
  snapshots: BalanceSnapshot[];
  year: number;
  month: number;
}): DashboardPayload {
  const bal = effectiveBalance(
    params.account.balance,
    params.settings.use_fixed_balance,
    params.settings.fixed_balance
  );
  const monthStats = buildMonthStats({
    year: params.year,
    month: params.month,
    deals: params.deals,
    balance: bal,
    dailyTargetPercent: params.settings.daily_target_percent,
    epsilon: params.settings.breakeven_epsilon,
  });

  // Chart: toàn bộ lịch sử có sẵn (từ deal đầu / snapshot), không cắt theo tháng
  const balanceSeries = buildBalanceSeries({
    currentBalance: params.account.balance,
    currentEquity: params.account.equity,
    deals: params.deals,
    snapshots: params.snapshots,
  });

  const recentDeals = [...params.deals]
    .filter((d) => d.deal_type === "buy" || d.deal_type === "sell")
    .sort(
      (a, b) =>
        new Date(b.closed_at).getTime() - new Date(a.closed_at).getTime()
    )
    .slice(0, 40);

  return {
    mode: params.mode,
    account: params.account,
    settings: params.settings,
    effectiveBalance: bal,
    dailyTargetMoney: bal * (params.settings.daily_target_percent / 100),
    month: monthStats,
    balanceSeries,
    recentDeals,
    syncedAt: params.account.last_sync_at,
  };
}

export function getDemoDashboard(year: number, month: number): DashboardPayload {
  const snapshots = buildDemoSnapshots(DEMO_ACCOUNT.balance);
  return buildPayload({
    mode: "demo",
    account: DEMO_ACCOUNT,
    settings: DEMO_SETTINGS,
    deals: DEMO_DEALS,
    snapshots,
    year,
    month,
  });
}

export async function getLiveDashboard(
  year: number,
  month: number,
  login?: string
): Promise<DashboardPayload | null> {
  const sb = createServiceClient();
  if (!sb) return null;

  let accountQuery = sb.from("accounts").select("*").order("updated_at", {
    ascending: false,
  });
  if (login) accountQuery = accountQuery.eq("login", login);
  const { data: accounts, error: accErr } = await accountQuery.limit(1);
  if (accErr || !accounts?.length) return null;

  const accountRow = accounts[0] as Record<string, unknown>;
  const account: Account = {
    id: String(accountRow.id),
    login: String(accountRow.login),
    name: accountRow.name == null ? null : String(accountRow.name),
    currency: String(accountRow.currency ?? "USD"),
    balance: Number(accountRow.balance ?? 0),
    equity: Number(accountRow.equity ?? 0),
    floating: Number(accountRow.floating ?? 0),
    broker: accountRow.broker == null ? null : String(accountRow.broker),
    server_name:
      accountRow.server_name == null ? null : String(accountRow.server_name),
    last_sync_at:
      accountRow.last_sync_at == null
        ? null
        : String(accountRow.last_sync_at),
  };

  const { data: settingsRow } = await sb
    .from("account_settings")
    .select("*")
    .eq("account_id", account.id)
    .maybeSingle();

  const settings: AccountSettings = settingsRow
    ? {
        account_id: account.id,
        daily_target_percent: Number(settingsRow.daily_target_percent ?? 5),
        percent_step: Number(settingsRow.percent_step ?? 0.5),
        use_fixed_balance: Boolean(settingsRow.use_fixed_balance),
        fixed_balance: Number(settingsRow.fixed_balance ?? 0),
        breakeven_epsilon: Number(settingsRow.breakeven_epsilon ?? 0.01),
      }
    : {
        account_id: account.id,
        daily_target_percent: 5,
        percent_step: 0.5,
        use_fixed_balance: false,
        fixed_balance: 0,
        breakeven_epsilon: 0.01,
      };

  // Lấy toàn bộ deals (lịch sử dài) — cần cho Balance Growth từ tháng 7 trở đi
  const { data: dealRows } = await sb
    .from("deals")
    .select("*")
    .eq("account_id", account.id)
    .order("closed_at", { ascending: true })
    .limit(20000);

  const { data: snapRows } = await sb
    .from("balance_snapshots")
    .select("*")
    .eq("account_id", account.id)
    .order("captured_at", { ascending: true })
    .limit(5000);

  const deals = (dealRows ?? []).map((r) =>
    mapDeal(r as Record<string, unknown>)
  );
  const snapshots: BalanceSnapshot[] = (snapRows ?? []).map((r) => ({
    id: String(r.id),
    account_id: String(r.account_id),
    balance: Number(r.balance),
    equity: Number(r.equity),
    captured_at: String(r.captured_at),
  }));

  return buildPayload({
    mode: "live",
    account,
    settings,
    deals,
    snapshots,
    year,
    month,
  });
}

export async function getDashboard(
  year: number,
  month: number,
  login?: string
): Promise<DashboardPayload> {
  if (isSupabaseConfigured()) {
    const live = await getLiveDashboard(year, month, login);
    if (live) return live;
  }
  return getDemoDashboard(year, month);
}
