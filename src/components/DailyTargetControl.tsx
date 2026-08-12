"use client";

import { Minus, Plus } from "lucide-react";

export function DailyTargetControl({
  value,
  step,
  onChange,
}: {
  value: number;
  step: number;
  onChange: (next: number) => void;
}) {
  return (
    <div className="rounded-xl border border-[var(--border)] bg-[var(--panel)] px-4 py-3.5">
      <div className="text-[11px] font-medium uppercase tracking-[0.14em] text-[var(--muted)]">
        Daily target % (±{step})
      </div>
      <div className="mt-2 flex items-center gap-2">
        <button
          type="button"
          aria-label="Decrease target"
          className="flex h-9 w-9 items-center justify-center rounded-lg border border-[var(--border)] bg-[var(--panel-2)] text-[var(--text)] transition hover:border-[var(--blue)] hover:text-[var(--blue)]"
          onClick={() => onChange(Math.max(0, Math.round((value - step) * 10) / 10))}
        >
          <Minus size={16} />
        </button>
        <input
          className="h-9 w-full rounded-lg border border-[var(--border)] bg-[var(--bg-elevated)] px-2 text-center font-mono text-lg font-semibold text-[var(--text)] outline-none focus:border-[var(--blue)]"
          value={value.toFixed(1)}
          onChange={(e) => {
            const raw = e.target.value.replace("%", "").replace(",", ".").trim();
            const n = Number(raw);
            if (!Number.isNaN(n)) onChange(Math.min(1000, Math.max(0, n)));
          }}
        />
        <button
          type="button"
          aria-label="Increase target"
          className="flex h-9 w-9 items-center justify-center rounded-lg border border-[var(--border)] bg-[var(--panel-2)] text-[var(--text)] transition hover:border-[var(--blue)] hover:text-[var(--blue)]"
          onClick={() =>
            onChange(Math.min(1000, Math.round((value + step) * 10) / 10))
          }
        >
          <Plus size={16} />
        </button>
      </div>
    </div>
  );
}
