"use client";

import {
  Area,
  AreaChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";
import { format } from "date-fns";

export function BalanceChart({
  series,
  currency,
}: {
  series: { t: string; balance: number; equity: number }[];
  currency: string;
}) {
  const data = series.map((p) => ({
    ...p,
    label: format(new Date(p.t), "dd MMM"),
    full: format(new Date(p.t), "dd MMM yyyy HH:mm"),
  }));

  const first = data[0]?.balance;
  const last = data[data.length - 1]?.balance;
  const delta =
    first != null && last != null ? last - first : 0;
  const deltaPct =
    first && first !== 0 ? (100 * delta) / first : 0;
  const up = delta >= 0;

  return (
    <div className="flex h-[340px] w-full flex-col rounded-xl border border-[var(--border)] bg-[var(--panel)] p-4">
      <div className="mb-3 flex items-start justify-between gap-3">
        <div>
          <div className="text-[11px] font-medium uppercase tracking-[0.16em] text-[var(--muted)]">
            Account equity
          </div>
          <div className="mt-0.5 text-base font-semibold text-[var(--text)]">
            Balance growth
          </div>
        </div>
        <div className="text-right">
          <div className="font-mono text-lg font-semibold tabular-nums text-[var(--text)]">
            {last != null
              ? last.toLocaleString("en-US", { maximumFractionDigits: 2 })
              : "—"}{" "}
            <span className="text-xs font-normal text-[var(--muted)]">
              {currency}
            </span>
          </div>
          <div
            className={`text-sm font-medium tabular-nums ${
              up ? "text-[var(--green)]" : "text-[var(--red)]"
            }`}
          >
            {up ? "+" : ""}
            {delta.toLocaleString("en-US", { maximumFractionDigits: 2 })} (
            {up ? "+" : ""}
            {deltaPct.toFixed(2)}%)
            <span className="ml-1 text-xs font-normal text-[var(--muted)]">
              · {data.length} pts
            </span>
          </div>
        </div>
      </div>

      {data.length < 2 ? (
        <div className="flex flex-1 items-center justify-center rounded-lg border border-dashed border-[var(--border)] bg-[var(--bg-elevated)] px-6 text-center text-sm text-[var(--muted)]">
          Chưa đủ lịch sử để vẽ curve. Attach EA{" "}
          <span className="mx-1 font-mono text-[var(--text)]">
            TradingJourneySync
          </span>{" "}
          (lookback 400 ngày) để đồng bộ từ tháng 7.
        </div>
      ) : (
        <ResponsiveContainer width="100%" height="100%">
          <AreaChart data={data} margin={{ top: 8, right: 8, left: 0, bottom: 0 }}>
            <defs>
              <linearGradient id="eqFill" x1="0" y1="0" x2="0" y2="1">
                <stop
                  offset="0%"
                  stopColor={up ? "#21c17a" : "#ef5b5b"}
                  stopOpacity={0.28}
                />
                <stop
                  offset="100%"
                  stopColor={up ? "#21c17a" : "#ef5b5b"}
                  stopOpacity={0.02}
                />
              </linearGradient>
            </defs>
            <CartesianGrid stroke="#243041" strokeDasharray="3 3" vertical={false} />
            <XAxis
              dataKey="label"
              tick={{ fill: "#8b97a8", fontSize: 11, fontFamily: "var(--font-body)" }}
              axisLine={{ stroke: "#2a3545" }}
              tickLine={false}
              minTickGap={36}
            />
            <YAxis
              tick={{ fill: "#8b97a8", fontSize: 11, fontFamily: "var(--font-mono)" }}
              axisLine={false}
              tickLine={false}
              width={72}
              domain={["auto", "auto"]}
              tickFormatter={(v) =>
                Number(v).toLocaleString("en-US", { maximumFractionDigits: 0 })
              }
            />
            <Tooltip
              contentStyle={{
                background: "#151c26",
                border: "1px solid #2a3545",
                borderRadius: 10,
                color: "#e8eef6",
                fontSize: 12,
              }}
              labelFormatter={(_, payload) =>
                payload?.[0]?.payload?.full ?? ""
              }
              formatter={(value) => {
                const n = typeof value === "number" ? value : Number(value);
                return [
                  Number.isFinite(n)
                    ? n.toLocaleString("en-US", { maximumFractionDigits: 2 })
                    : "—",
                  "Balance",
                ];
              }}
            />
            <Area
              type="monotone"
              dataKey="balance"
              stroke={up ? "#21c17a" : "#ef5b5b"}
              strokeWidth={2.25}
              fill="url(#eqFill)"
              dot={false}
              activeDot={{ r: 4, strokeWidth: 0 }}
              isAnimationActive
            />
          </AreaChart>
        </ResponsiveContainer>
      )}
    </div>
  );
}
