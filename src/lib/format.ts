export function formatMoney(
  value: number,
  currency = "USD",
  signed = false
): string {
  const abs = Math.abs(value);
  const body =
    currency === "USD"
      ? `$${abs.toLocaleString("en-US", {
          minimumFractionDigits: 2,
          maximumFractionDigits: 2,
        })}`
      : `${abs.toLocaleString("en-US", {
          minimumFractionDigits: 2,
          maximumFractionDigits: 2,
        })} ${currency}`;

  if (!signed) return body;
  const sign = value >= 0 ? "+" : "-";
  return `${sign}${body}`;
}

export function formatPercent(value: number, digits = 2): string {
  const sign = value >= 0 ? "+" : "";
  return `${sign}${value.toFixed(digits)}%`;
}

export function monthName(month: number): string {
  return (
    [
      "January",
      "February",
      "March",
      "April",
      "May",
      "June",
      "July",
      "August",
      "September",
      "October",
      "November",
      "December",
    ][month - 1] ?? "Unknown"
  );
}

export function clampPercent(v: number): number {
  if (Number.isNaN(v) || v < 0) return 0;
  if (v > 1000) return 1000;
  return Math.round(v * 10) / 10;
}
