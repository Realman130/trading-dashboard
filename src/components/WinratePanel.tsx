"use client";

import { formatMoney, formatPercent } from "@/lib/format";
import type { MonthStats } from "@/lib/types";
import { MetricCard } from "./MetricCard";

export function WinratePanel({
  month,
  currency,
}: {
  month: MonthStats;
  currency: string;
}) {
  const decided = month.wins + month.losses;
  const winPct = month.winrate;

  return (
    <div className="space-y-3">
      <div className="grid grid-cols-2 gap-3">
        <MetricCard
          title="Monthly Winrate"
          value={`${winPct.toFixed(1)}%`}
          tone={winPct >= 50 ? "green" : winPct > 0 ? "amber" : "neutral"}
        />
        <MetricCard
          title="W / L / BE"
          value={`${month.wins} / ${month.losses} / ${month.breakeven}`}
          tone="neutral"
        />
        <MetricCard
          title="Profit Factor"
          value={
            month.profitFactor >= 100
              ? "∞"
              : month.profitFactor.toFixed(2)
          }
          tone={month.profitFactor >= 1.2 ? "green" : "amber"}
        />
        <MetricCard
          title="Expectancy"
          value={formatMoney(month.expectancy, currency, true)}
          tone={month.expectancy >= 0 ? "green" : "red"}
        />
      </div>

      <div className="rounded-xl border border-[var(--border)] bg-[var(--panel-2)] p-4">
        <div className="mb-2 flex justify-between text-xs text-[var(--muted)]">
          <span>Win distribution ({decided} closed trades)</span>
          <span>{formatPercent(winPct, 1)}</span>
        </div>
        <div className="h-3 overflow-hidden rounded-full bg-[var(--panel-3)]">
          <div
            className="h-full rounded-full bg-gradient-to-r from-[var(--green)] to-teal-300 transition-all duration-500"
            style={{ width: `${Math.min(100, Math.max(0, winPct))}%` }}
          />
        </div>
        <div className="mt-3 grid grid-cols-2 gap-2 text-xs text-[var(--muted)]">
          <div>
            Avg win:{" "}
            <span className="text-[var(--green)]">
              {formatMoney(month.avgWin, currency, true)}
            </span>
          </div>
          <div>
            Avg loss:{" "}
            <span className="text-[var(--red)]">
              {formatMoney(-month.avgLoss, currency, true)}
            </span>
          </div>
        </div>
      </div>
    </div>
  );
}
