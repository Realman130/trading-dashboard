import { DashboardApp } from "@/components/DashboardApp";
import { getDashboard } from "@/lib/dashboard";

export const dynamic = "force-dynamic";

export default async function Home() {
  const now = new Date();
  // Demo data gắn tháng 8/2026 — ưu tiên tháng đó khi chưa có live data
  const year = now.getFullYear();
  const month = now.getMonth() + 1;
  const initial = await getDashboard(year, month);

  return <DashboardApp initial={initial} />;
}
