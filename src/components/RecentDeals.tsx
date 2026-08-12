"use client";

import { format } from "date-fns";
import { formatMoney } from "@/lib/format";
import type { Deal } from "@/lib/types";

export function RecentDeals({
  deals,
  currency,
}: {
  deals: Deal[];
  currency: string;
}) {
  return (
    <div className="rounded-xl border border-[var(--border)] bg-[var(--panel)] overflow-hidden">
      <div className="border-b border-[var(--border-dim)] px-4 py-3">
        <div className="text-[11px] uppercase tracking-[0.14em] text-[var(--muted)]">
          Closed orders (scan)
        </div>
        <div className="font-[family-name:var(--font-display)] text-sm">
          Latest exits aggregated into daily PnL
        </div>
      </div>
      <div className="max-h-[320px] overflow-auto">
        <table className="w-full text-left text-xs">
          <thead className="sticky top-0 bg-[var(--panel-2)] text-[var(--muted)]">
            <tr>
              <th className="px-3 py-2 font-medium">Time</th>
              <th className="px-3 py-2 font-medium">Symbol</th>
              <th className="px-3 py-2 font-medium">Side</th>
              <th className="px-3 py-2 font-medium">Net</th>
            </tr>
          </thead>
          <tbody>
            {deals.map((d) => {
              const net = d.net_pnl ?? d.profit + d.commission + d.swap;
              return (
                <tr
                  key={d.id}
                  className="border-t border-[var(--border-dim)]/70 hover:bg-white/[0.02]"
                >
                  <td className="px-3 py-2 font-mono text-[var(--muted)]">
                    {format(new Date(d.closed_at), "dd MMM HH:mm")}
                  </td>
                  <td className="px-3 py-2">{d.symbol}</td>
                  <td className="px-3 py-2 uppercase text-[var(--muted)]">
                    {d.deal_type}/{d.entry_type}
                  </td>
                  <td
                    className={`px-3 py-2 font-mono ${
                      net >= 0 ? "text-[var(--green)]" : "text-[var(--red)]"
                    }`}
                  >
                    {formatMoney(net, currency, true)}
                  </td>
                </tr>
              );
            })}
            {deals.length === 0 && (
              <tr>
                <td
                  colSpan={4}
                  className="px-3 py-8 text-center text-[var(--muted)]"
                >
                  Chưa có deal đóng. Sync từ MT5 để bắt đầu.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>
    </div>
  );
}
