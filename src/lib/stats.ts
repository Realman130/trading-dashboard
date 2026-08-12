import {
  addMonths,
  eachDayOfInterval,
  endOfMonth,
  format,
  getDaysInMonth,
  isSameDay,
  startOfDay,
  startOfMonth,
} from "date-fns";
import type {
  BalanceSnapshot,
  DayCell,
  DayStatus,
  Deal,
  MonthStats,
} from "./types";

const CLOSE_ENTRIES = new Set(["out", "inout", "out_by"]);

export function isTradeDeal(deal: Deal): boolean {
  // Cashflow lưu tạm [[cf:...]] / magic=-9001 không tính winrate / daily target
  if (deal.magic === -9001) return false;
  if (String(deal.comment ?? "").startsWith("[[cf:")) return false;
  return deal.deal_type === "buy" || deal.deal_type === "sell";
}

export function dealNet(deal: Deal): number {
  return deal.net_pnl ?? deal.profit + deal.commission + deal.swap;
}

export function effectiveBalance(
  balance: number,
  useFixed: boolean,
  fixed: number
): number {
  const b = useFixed ? fixed : balance;
  return b < 0 ? 0 : b;
}

export function dayPercentOnBalance(dayPnl: number, balance: number): number {
  if (balance <= 0) return 0;
  return (100 * dayPnl) / balance;
}

function dayStatus(
  pnl: number,
  targetMoney: number,
  epsilon: number
): DayStatus {
  if (Math.abs(pnl) <= epsilon) return "flat";
  if (pnl >= targetMoney - epsilon) return "hit";
  if (pnl < -epsilon) return "loss";
  return "under";
}

export function buildMonthStats(params: {
  year: number;
  month: number;
  deals: Deal[];
  balance: number;
  dailyTargetPercent: number;
  epsilon?: number;
  now?: Date;
}): MonthStats {
  const {
    year,
    month,
    deals,
    balance,
    dailyTargetPercent,
    epsilon = 0.01,
    now = new Date(),
  } = params;

  const daysInMonth = getDaysInMonth(new Date(year, month - 1, 1));
  const targetMoney = balance * (dailyTargetPercent / 100);

  const dayMap = new Map<
    number,
    { pnl: number; trades: number; wins: number; losses: number }
  >();
  for (let d = 1; d <= daysInMonth; d++) {
    dayMap.set(d, { pnl: 0, trades: 0, wins: 0, losses: 0 });
  }

  let wins = 0;
  let losses = 0;
  let breakeven = 0;
  let grossWin = 0;
  let grossLoss = 0;

  for (const deal of deals) {
    if (!isTradeDeal(deal)) continue;

    const closed = new Date(deal.closed_at);
    if (closed.getFullYear() !== year || closed.getMonth() + 1 !== month) {
      continue;
    }

    const day = closed.getDate();
    const bucket = dayMap.get(day);
    if (!bucket) continue;

    const net = dealNet(deal);
    bucket.pnl += net;

    if (CLOSE_ENTRIES.has(deal.entry_type)) {
      bucket.trades += 1;
      if (net > epsilon) {
        bucket.wins += 1;
        wins += 1;
        grossWin += net;
      } else if (net < -epsilon) {
        bucket.losses += 1;
        losses += 1;
        grossLoss += Math.abs(net);
      } else {
        breakeven += 1;
      }
    }
  }

  const days: DayCell[] = [];
  let monthRealized = 0;
  let daysHitTarget = 0;
  let daysTraded = 0;
  let best: MonthStats["bestDay"] = null;
  let worst: MonthStats["worstDay"] = null;

  for (let d = 1; d <= daysInMonth; d++) {
    const bucket = dayMap.get(d)!;
    const pct = dayPercentOnBalance(bucket.pnl, balance);
    const status = dayStatus(bucket.pnl, targetMoney, epsilon);
    const date = format(new Date(year, month - 1, d), "yyyy-MM-dd");
    const isToday = isSameDay(now, new Date(year, month - 1, d));

    monthRealized += bucket.pnl;
    if (Math.abs(bucket.pnl) > epsilon) daysTraded += 1;
    if (status === "hit") daysHitTarget += 1;

    if (!best || bucket.pnl > best.pnl) best = { day: d, pnl: bucket.pnl, pct };
    if (!worst || bucket.pnl < worst.pnl)
      worst = { day: d, pnl: bucket.pnl, pct };

    days.push({
      day: d,
      date,
      need: targetMoney,
      got: bucket.pnl,
      pctOnBalance: pct,
      trades: bucket.trades,
      wins: bucket.wins,
      losses: bucket.losses,
      status,
      isToday,
    });
  }

  const decided = wins + losses;
  const winrate = decided > 0 ? (100 * wins) / decided : 0;
  const profitFactor =
    grossLoss > 0 ? grossWin / grossLoss : grossWin > 0 ? Infinity : 0;
  const avgWin = wins > 0 ? grossWin / wins : 0;
  const avgLoss = losses > 0 ? grossLoss / losses : 0;
  const expectancy =
    decided > 0
      ? (wins / decided) * avgWin - (losses / decided) * avgLoss
      : 0;

  return {
    year,
    month,
    daysInMonth,
    days,
    monthRealized,
    monthPctOnBalance: dayPercentOnBalance(monthRealized, balance),
    daysHitTarget,
    daysTraded,
    bestDay: best,
    worstDay: worst,
    wins,
    losses,
    breakeven,
    winrate,
    profitFactor: Number.isFinite(profitFactor) ? profitFactor : 999,
    avgWin,
    avgLoss,
    expectancy,
  };
}

function dayKey(d: Date): string {
  return format(startOfDay(d), "yyyy-MM-dd");
}

function downsampleDaily(
  points: { t: string; balance: number; equity: number }[]
): { t: string; balance: number; equity: number }[] {
  if (points.length === 0) return [];
  const byDay = new Map<string, { t: string; balance: number; equity: number }>();
  for (const p of points) {
    byDay.set(dayKey(new Date(p.t)), p);
  }
  return [...byDay.entries()]
    .sort((a, b) => a[0].localeCompare(b[0]))
    .map(([, v]) => v);
}

/** Ưu tiên curve/snapshots nhiều ngày; không thì reconstruct từ deals. */
export function buildBalanceSeries(params: {
  currentBalance: number;
  currentEquity?: number;
  deals: Deal[];
  snapshots: BalanceSnapshot[];
  from?: Date;
  to?: Date;
}): { t: string; balance: number; equity: number }[] {
  const {
    currentBalance,
    currentEquity = currentBalance,
    deals,
    snapshots,
    to = new Date(),
  } = params;

  const sortedSnaps = [...snapshots].sort(
    (a, b) =>
      new Date(a.captured_at).getTime() - new Date(b.captured_at).getTime()
  );

  const snapDays = new Set(
    sortedSnaps.map((s) => dayKey(new Date(s.captured_at)))
  );

  if (snapDays.size >= 2) {
    const series = downsampleDaily(
      sortedSnaps.map((s) => ({
        t: s.captured_at,
        balance: Number(s.balance),
        equity: Number(s.equity),
      }))
    );
    const last = series[series.length - 1];
    if (
      !last ||
      Math.abs(last.balance - currentBalance) > 0.01 ||
      dayKey(new Date(last.t)) !== dayKey(to)
    ) {
      series.push({
        t: to.toISOString(),
        balance: currentBalance,
        equity: currentEquity,
      });
    }
    return series;
  }

  const sortedDeals = [...deals].sort(
    (a, b) =>
      new Date(a.closed_at).getTime() - new Date(b.closed_at).getTime()
  );

  if (sortedDeals.length === 0) {
    return [
      {
        t: to.toISOString(),
        balance: currentBalance,
        equity: currentEquity,
      },
    ];
  }

  const totalNet = sortedDeals.reduce((sum, d) => sum + dealNet(d), 0);
  let cursor = currentBalance - totalNet;
  if (!Number.isFinite(cursor)) cursor = 0;

  const raw: { t: string; balance: number; equity: number }[] = [];
  const firstT = new Date(sortedDeals[0].closed_at);
  raw.push({
    t: new Date(firstT.getTime() - 60_000).toISOString(),
    balance: cursor,
    equity: cursor,
  });

  for (const d of sortedDeals) {
    cursor += dealNet(d);
    raw.push({
      t: d.closed_at,
      balance: Math.round(cursor * 100) / 100,
      equity: Math.round(cursor * 100) / 100,
    });
  }

  raw.push({
    t: to.toISOString(),
    balance: currentBalance,
    equity: currentEquity,
  });

  let series = downsampleDaily(raw);
  if (params.from) {
    const fromMs = params.from.getTime();
    series = series.filter((p) => new Date(p.t).getTime() >= fromMs);
    if (series.length === 0) {
      series = [
        {
          t: params.from.toISOString(),
          balance: currentBalance,
          equity: currentEquity,
        },
      ];
    }
  }
  return series;
}

export function shiftYearMonth(
  year: number,
  month: number,
  offset: number
): { year: number; month: number } {
  const d = addMonths(new Date(year, month - 1, 1), offset);
  return { year: d.getFullYear(), month: d.getMonth() + 1 };
}

export function calendarStartWeekday(year: number, month: number): number {
  return startOfMonth(new Date(year, month - 1, 1)).getDay();
}

export function monthBounds(year: number, month: number): {
  from: Date;
  to: Date;
} {
  const from = startOfMonth(new Date(year, month - 1, 1));
  const to = endOfMonth(from);
  return { from, to };
}

export function listMonthDates(year: number, month: number): Date[] {
  const { from, to } = monthBounds(year, month);
  return eachDayOfInterval({ start: from, end: to });
}
