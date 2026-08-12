"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { ChevronLeft, ChevronRight, Radio, RefreshCw } from "lucide-react";
import { BalanceChart } from "@/components/BalanceChart";
import { DailyTargetControl } from "@/components/DailyTargetControl";
import { MetricCard } from "@/components/MetricCard";
import { PnLCalendar } from "@/components/PnLCalendar";
import { RecentDeals } from "@/components/RecentDeals";
import { WinratePanel } from "@/components/WinratePanel";
import { formatMoney, formatPercent, monthName } from "@/lib/format";
import { effectiveBalance, shiftYearMonth } from "@/lib/stats";
import { createBrowserClient } from "@/lib/supabase";
import type { DashboardPayload, DayCell, MonthStats } from "@/lib/types";

function applyTargetToMonth(
  month: MonthStats,
  balance: number,
  targetPercent: number,
  epsilon: number
): MonthStats {
  const need = balance * (targetPercent / 100);
  const days: DayCell[] = month.days.map((d) => {
    let status: DayCell["status"] = "flat";
    if (Math.abs(d.got) <= epsilon) status = "flat";
    else if (d.got >= need - epsilon) status = "hit";
    else if (d.got < -epsilon) status = "loss";
    else status = "under";

    return {
      ...d,
      need,
      pctOnBalance: balance > 0 ? (100 * d.got) / balance : 0,
      status,
    };
  });

  return {
    ...month,
    days,
    daysHitTarget: days.filter((d) => d.status === "hit").length,
    monthPctOnBalance:
      balance > 0 ? (100 * month.monthRealized) / balance : 0,
  };
}

export function DashboardApp({ initial }: { initial: DashboardPayload }) {
  const [data, setData] = useState(initial);
  const [year, setYear] = useState(initial.month.year);
  const [month, setMonth] = useState(initial.month.month);
  const [target, setTarget] = useState(initial.settings.daily_target_percent);
  const [loading, setLoading] = useState(false);
  const [livePulse, setLivePulse] = useState(false);

  const currency = data.account.currency;
  const step = data.settings.percent_step || 0.5;

  const refresh = useCallback(
    async (y: number, m: number, keepTarget?: number) => {
      setLoading(true);
      try {
        const res = await fetch(`/api/dashboard?year=${y}&month=${m}`, {
          cache: "no-store",
        });
        const json = (await res.json()) as DashboardPayload;
        setData(json);
        setYear(json.month.year);
        setMonth(json.month.month);
        setTarget(keepTarget ?? json.settings.daily_target_percent);
      } finally {
        setLoading(false);
      }
    },
    []
  );

  const bal = effectiveBalance(
    data.account.balance,
    data.settings.use_fixed_balance,
    data.settings.fixed_balance
  );

  const view = useMemo(
    () =>
      applyTargetToMonth(
        data.month,
        bal,
        target,
        data.settings.breakeven_epsilon
      ),
    [data.month, bal, target, data.settings.breakeven_epsilon]
  );

  const dailyTargetMoney = bal * (target / 100);

  async function persistTarget(next: number) {
    setTarget(next);
    await fetch("/api/settings", {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        account_id: data.account.id,
        login: data.account.login,
        daily_target_percent: next,
      }),
    });
  }

  function nav(offset: number) {
    const next = shiftYearMonth(year, month, offset);
    void refresh(next.year, next.month, target);
  }

  useEffect(() => {
    const sb = createBrowserClient();
    if (!sb || data.mode !== "live") return;

    const bump = () => {
      setLivePulse(true);
      void refresh(year, month, target);
      setTimeout(() => setLivePulse(false), 1200);
    };

    const channel = sb
      .channel("trading-journey")
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "deals" },
        bump
      )
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "accounts" },
        bump
      )
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "balance_snapshots" },
        bump
      )
      .subscribe();

    return () => {
      void sb.removeChannel(channel);
    };
  }, [data.mode, year, month, target, refresh]);

  useEffect(() => {
    if (data.mode === "live") return;
    const id = setInterval(() => void refresh(year, month, target), 30000);
    return () => clearInterval(id);
  }, [data.mode, year, month, target, refresh]);

  const mtdTone =
    view.monthRealized >= 0 ? ("green" as const) : ("red" as const);

  return (
    <div className="relative min-h-screen overflow-hidden bg-[var(--bg)] text-[var(--text)]">
      <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(ellipse_at_top,_rgba(59,130,246,0.08),_transparent_50%)]" />

      <main className="relative mx-auto max-w-[1400px] px-4 py-6 sm:px-6">
        <header className="mb-5 flex flex-wrap items-center justify-between gap-3">
          <div>
            <p className="text-[11px] font-medium uppercase tracking-[0.18em] text-[var(--blue)]">
              Account MetriX
            </p>
            <h1 className="text-2xl font-semibold tracking-tight sm:text-[28px]">
              Trading Journey
            </h1>
            <p className="mt-1 text-sm text-[var(--muted)]">
              Account {data.account.login}
              {data.account.name ? ` · ${data.account.name}` : ""} ·{" "}
              {data.mode === "demo" ? "Demo mode" : "Live · Supabase realtime"}
              {data.syncedAt
                ? ` · synced ${new Date(data.syncedAt).toLocaleString()}`
                : ""}
            </p>
          </div>

          <div className="flex items-center gap-2">
            <span
              className={`inline-flex items-center gap-1.5 rounded-full border px-3 py-1 text-xs ${
                livePulse
                  ? "border-[var(--green)] text-[var(--green)]"
                  : "border-[var(--border)] text-[var(--muted)]"
              }`}
            >
              <Radio size={12} className={livePulse ? "animate-pulse" : ""} />
              {data.mode === "live" ? "Realtime" : "Local demo"}
            </span>
            <button
              type="button"
              onClick={() => void refresh(year, month, target)}
              className="inline-flex items-center gap-1.5 rounded-lg border border-[var(--border)] bg-[var(--panel-2)] px-3 py-1.5 text-xs hover:bg-[var(--panel-3)]"
            >
              <RefreshCw size={14} className={loading ? "animate-spin" : ""} />
              Refresh
            </button>
          </div>
        </header>

        <div className="mb-4 flex flex-wrap items-center justify-center gap-2">
          <button
            type="button"
            onClick={() => nav(-1)}
            className="rounded-lg border border-[var(--border)] bg-[var(--panel-3)] p-2 hover:bg-[var(--panel)]"
          >
            <ChevronLeft size={16} />
          </button>
          <div className="min-w-[180px] text-center text-lg font-semibold tracking-tight text-[var(--text)]">
            {monthName(month)} {year}
          </div>
          <button
            type="button"
            onClick={() => nav(1)}
            className="rounded-lg border border-[var(--border)] bg-[var(--panel-3)] p-2 hover:bg-[var(--panel)]"
          >
            <ChevronRight size={16} />
          </button>
          <button
            type="button"
            onClick={() => {
              const now = new Date();
              void refresh(now.getFullYear(), now.getMonth() + 1, target);
            }}
            className="ml-2 rounded-lg border border-[var(--blue)] bg-[var(--blue-bg)] px-3 py-1.5 text-xs font-medium text-[var(--blue)]"
          >
            TODAY
          </button>
        </div>

        <section className="mb-3 grid gap-3 sm:grid-cols-2 lg:grid-cols-5">
          <MetricCard
            title="Balance"
            value={formatMoney(bal, currency)}
          />
          <DailyTargetControl
            value={target}
            step={step}
            onChange={(v) => void persistTarget(v)}
          />
          <MetricCard
            title="Min Profit / Day"
            value={formatMoney(dailyTargetMoney, currency)}
            tone="amber"
          />
          <MetricCard
            title="MTD Realized"
            value={formatMoney(view.monthRealized, currency, true)}
            tone={mtdTone}
          />
          <MetricCard
            title="Days Hit Target"
            value={`${view.daysHitTarget} / ${view.daysTraded}`}
          />
        </section>

        <p className="mb-4 text-xs text-[var(--muted)]">
          Công thức: Min/Day = Balance × Daily% · ví dụ{" "}
          {formatMoney(bal, currency)} × {target.toFixed(1)}% ={" "}
          {formatMoney(dailyTargetMoney, currency)}
        </p>

        <div className="grid gap-4 lg:grid-cols-[1.4fr_0.9fr]">
          <div className="space-y-4">
            <BalanceChart series={data.balanceSeries} currency={currency} />
            <PnLCalendar
              year={year}
              month={month}
              days={view.days}
              currency={currency}
            />
          </div>
          <div className="space-y-4">
            <WinratePanel month={view} currency={currency} />
            <RecentDeals deals={data.recentDeals} currency={currency} />
          </div>
        </div>

        <footer className="mt-5 rounded-xl border border-[var(--border)] bg-[var(--panel-2)] px-4 py-3 text-xs text-[var(--muted)]">
          <div className="text-[var(--text)]">
            MTD: {formatMoney(view.monthRealized, currency, true)} (
            {formatPercent(view.monthPctOnBalance, 2)} bal) | Target:{" "}
            {target.toFixed(1)}%/day | Hit: {view.daysHitTarget}/
            {view.daysTraded} days | Winrate: {view.winrate.toFixed(1)}%
          </div>
          <div className="mt-1">
            Legend: Green=hit target | Amber=under target | Red=loss | Blue
            ring=today
          </div>
        </footer>
      </main>
    </div>
  );
}
