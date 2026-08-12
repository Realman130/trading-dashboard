import { NextRequest, NextResponse } from "next/server";
import { createServiceClient, isSupabaseConfigured } from "@/lib/supabase";
import type { DealType, IngestPayload } from "@/lib/types";

function unauthorized() {
  return NextResponse.json({ error: "Unauthorized" }, { status: 401 });
}

const TRADE_TYPES = new Set(["buy", "sell"]);
const CASHFLOW_TYPES = new Set([
  "balance",
  "credit",
  "charge",
  "correction",
  "bonus",
  "commission",
  "other",
]);

/** Map về giá trị DB an toàn (kể cả khi chưa chạy migration 002). */
function toDbDealFields(d: {
  deal_type: string;
  symbol?: string;
  comment?: string;
  magic?: number;
}) {
  const raw = (d.deal_type || "other").toLowerCase();
  if (TRADE_TYPES.has(raw)) {
    return {
      deal_type: raw as DealType,
      symbol: d.symbol || "UNKNOWN",
      comment: d.comment ?? null,
      magic: d.magic ?? 0,
    };
  }
  const cf = CASHFLOW_TYPES.has(raw) ? raw : "other";
  // Lưu cashflow dưới deal_type=buy + marker — không đụng constraint cũ
  return {
    deal_type: "buy" as DealType,
    symbol: d.symbol && d.symbol.length ? d.symbol : "BALANCE",
    comment: `[[cf:${cf}]]${d.comment ?? ""}`,
    magic: -9001,
  };
}

export async function POST(req: NextRequest) {
  if (!isSupabaseConfigured()) {
    return NextResponse.json(
      {
        error:
          "Supabase chưa cấu hình. Thêm NEXT_PUBLIC_SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY.",
      },
      { status: 503 }
    );
  }

  const expected = process.env.INGEST_API_KEY;
  if (expected) {
    const got = req.headers.get("x-api-key") || req.headers.get("authorization");
    const token = got?.replace(/^Bearer\s+/i, "");
    if (token !== expected) return unauthorized();
  }

  const body = (await req.json()) as IngestPayload;
  if (!body?.login || typeof body.balance !== "number") {
    return NextResponse.json(
      { error: "login và balance là bắt buộc" },
      { status: 400 }
    );
  }

  const sb = createServiceClient();
  if (!sb) {
    return NextResponse.json({ error: "Supabase client missing" }, { status: 503 });
  }

  const floating =
    typeof body.equity === "number" ? body.equity - body.balance : 0;

  const { data: account, error: upsertErr } = await sb
    .from("accounts")
    .upsert(
      {
        login: String(body.login),
        name: body.name ?? null,
        currency: body.currency ?? "USD",
        balance: body.balance,
        equity: body.equity ?? body.balance,
        floating,
        broker: body.broker ?? null,
        server_name: body.server_name ?? null,
        last_sync_at: new Date().toISOString(),
      },
      { onConflict: "login" }
    )
    .select("*")
    .single();

  if (upsertErr || !account) {
    return NextResponse.json(
      { error: upsertErr?.message ?? "Upsert account failed" },
      { status: 500 }
    );
  }

  await sb.from("account_settings").upsert(
    {
      account_id: account.id,
      daily_target_percent: 5,
      percent_step: 0.5,
    },
    { onConflict: "account_id", ignoreDuplicates: true }
  );

  let dealsUpserted = 0;
  if (body.deals?.length) {
    const rows = body.deals.map((d) => {
      const mapped = toDbDealFields(d);
      return {
        account_id: account.id,
        ticket: d.ticket,
        position_id: d.position_id ?? null,
        symbol: mapped.symbol,
        magic: mapped.magic,
        deal_type: mapped.deal_type,
        entry_type: d.entry_type ?? "out",
        volume: d.volume ?? 0,
        price: d.price ?? 0,
        profit: d.profit,
        commission: d.commission ?? 0,
        swap: d.swap ?? 0,
        closed_at: d.closed_at,
        comment: mapped.comment,
      };
    });

    // Chunk upsert để tránh payload quá lớn
    const chunkSize = 500;
    for (let i = 0; i < rows.length; i += chunkSize) {
      const chunk = rows.slice(i, i + chunkSize);
      const { error: dealErr, count } = await sb.from("deals").upsert(chunk, {
        onConflict: "account_id,ticket",
        count: "exact",
      });
      if (dealErr) {
        return NextResponse.json({ error: dealErr.message }, { status: 500 });
      }
      dealsUpserted += count ?? chunk.length;
    }
  }

  let curveUpserted = 0;
  if (body.curve?.length) {
    // Thay curve cũ bằng curve mới từ MT5 (tránh chồng điểm rác)
    await sb
      .from("balance_snapshots")
      .delete()
      .eq("account_id", account.id);

    const snaps = body.curve.map((c) => ({
      account_id: account.id,
      balance: c.balance,
      equity: c.equity ?? c.balance,
      captured_at: c.captured_at,
    }));

    const chunkSize = 500;
    for (let i = 0; i < snaps.length; i += chunkSize) {
      const chunk = snaps.slice(i, i + chunkSize);
      const { error } = await sb.from("balance_snapshots").insert(chunk);
      if (error) {
        return NextResponse.json({ error: error.message }, { status: 500 });
      }
      curveUpserted += chunk.length;
    }
  } else if (body.snapshot !== false) {
    await sb.from("balance_snapshots").insert({
      account_id: account.id,
      balance: body.balance,
      equity: body.equity ?? body.balance,
      captured_at: new Date().toISOString(),
    });
  }

  return NextResponse.json({
    ok: true,
    account_id: account.id,
    deals_upserted: dealsUpserted,
    curve_points: curveUpserted,
  });
}
