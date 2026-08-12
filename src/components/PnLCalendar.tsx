"use client";

import { calendarStartWeekday } from "@/lib/stats";
import { formatMoney, formatPercent } from "@/lib/format";
import type { DayCell } from "@/lib/types";

const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

function cellClasses(day: DayCell | null): string {
  if (!day) return "border-[var(--border-dim)] bg-[var(--panel)] opacity-40";
  const base = day.isToday
    ? "ring-2 ring-[var(--blue)] ring-offset-0"
    : "";
  switch (day.status) {
    case "hit":
      return `${base} border-[var(--green)] bg-[var(--green-bg)]`;
    case "under":
      return `${base} border-[var(--amber)] bg-[var(--amber-bg)]`;
    case "loss":
      return `${base} border-[var(--red)] bg-[var(--red-bg)]`;
    case "flat":
      return `${base} border-[var(--border)] bg-[var(--neutral-bg)]`;
    default:
      return `${base} border-[var(--border-dim)] bg-[var(--panel)]`;
  }
}

export function PnLCalendar({
  year,
  month,
  days,
  currency,
}: {
  year: number;
  month: number;
  days: DayCell[];
  currency: string;
}) {
  const start = calendarStartWeekday(year, month);
  const byDay = new Map(days.map((d) => [d.day, d]));
  const cells: (DayCell | null)[] = [];

  for (let i = 0; i < 42; i++) {
    const actual = i - start + 1;
    if (actual < 1 || actual > days.length) cells.push(null);
    else cells.push(byDay.get(actual) ?? null);
  }

  return (
    <div className="space-y-2">
      <div className="grid grid-cols-7 gap-1.5">
        {WEEKDAYS.map((w) => (
          <div
            key={w}
            className="rounded-md border border-[var(--border-dim)] bg-[var(--panel-2)] py-1.5 text-center text-xs font-medium text-[var(--text)]"
          >
            {w}
          </div>
        ))}
      </div>
      <div className="grid grid-cols-7 gap-1.5">
        {cells.map((day, idx) => (
          <div
            key={idx}
            className={`min-h-[92px] rounded-lg border p-2 ${cellClasses(day)}`}
          >
            {day && (
              <>
                <div className="text-xs font-semibold text-[var(--text)]">
                  {day.day}
                </div>
                <div className="mt-1 space-y-0.5 font-mono text-[10px] leading-tight">
                  <div className="text-[var(--muted)]">
                    Need {formatMoney(day.need, currency)}
                  </div>
                  <div
                    className={
                      day.got > 0.01
                        ? "text-[var(--green)]"
                        : day.got < -0.01
                          ? "text-[var(--red)]"
                          : "text-[var(--muted)]"
                    }
                  >
                    Got {formatMoney(day.got, currency, true)}
                  </div>
                  <div
                    className={
                      day.status === "hit"
                        ? "text-[var(--green)]"
                        : day.status === "loss"
                          ? "text-[var(--red)]"
                          : day.status === "under"
                            ? "text-[var(--amber)]"
                            : "text-[var(--muted)]"
                    }
                  >
                    {formatPercent(day.pctOnBalance, 2)} / bal
                  </div>
                </div>
              </>
            )}
          </div>
        ))}
      </div>
    </div>
  );
}
