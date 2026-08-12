import { NextRequest, NextResponse } from "next/server";
import { getDashboard } from "@/lib/dashboard";

export async function GET(req: NextRequest) {
  const { searchParams } = new URL(req.url);
  const now = new Date();
  const year = Number(searchParams.get("year") ?? now.getFullYear());
  const month = Number(searchParams.get("month") ?? now.getMonth() + 1);
  const login = searchParams.get("login") ?? undefined;

  if (!Number.isFinite(year) || month < 1 || month > 12) {
    return NextResponse.json({ error: "Invalid year/month" }, { status: 400 });
  }

  const data = await getDashboard(year, month, login);
  return NextResponse.json(data, {
    headers: { "Cache-Control": "no-store" },
  });
}
