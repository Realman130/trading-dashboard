"use client";

import type { ReactNode } from "react";

export function MetricCard({
  title,
  value,
  tone = "neutral",
  children,
}: {
  title: string;
  value?: string;
  tone?: "neutral" | "green" | "red" | "amber" | "teal";
  children?: ReactNode;
}) {
  const tones: Record<string, string> = {
    neutral: "border-[var(--border)] bg-[var(--panel)]",
    green: "border-[var(--border)] bg-[var(--panel)]",
    red: "border-[var(--border)] bg-[var(--panel)]",
    amber: "border-[var(--border)] bg-[var(--panel)]",
    teal: "border-[var(--border)] bg-[var(--panel)]",
  };
  const valueColor: Record<string, string> = {
    neutral: "text-[var(--text)]",
    green: "text-[var(--green)]",
    red: "text-[var(--red)]",
    amber: "text-[var(--amber)]",
    teal: "text-[var(--blue)]",
  };

  return (
    <div className={`rounded-xl border px-4 py-3.5 ${tones[tone]}`}>
      <div className="text-[11px] font-medium uppercase tracking-[0.14em] text-[var(--muted)]">
        {title}
      </div>
      {value != null && (
        <div
          className={`mt-2 font-mono text-[22px] font-semibold leading-none tracking-tight tabular-nums ${valueColor[tone]}`}
        >
          {value}
        </div>
      )}
      {children}
    </div>
  );
}
