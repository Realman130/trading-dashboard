import { NextRequest, NextResponse } from "next/server";
import { clampPercent } from "@/lib/format";
import { createServiceClient, isSupabaseConfigured } from "@/lib/supabase";

export async function PATCH(req: NextRequest) {
  const body = await req.json();
  const percent = clampPercent(Number(body.daily_target_percent));
  const login = body.login as string | undefined;
  const accountId = body.account_id as string | undefined;

  // Demo mode: client giữ state local, API chỉ echo
  if (!isSupabaseConfigured()) {
    return NextResponse.json({
      ok: true,
      mode: "demo",
      daily_target_percent: percent,
    });
  }

  const sb = createServiceClient();
  if (!sb) {
    return NextResponse.json({ error: "Supabase missing" }, { status: 503 });
  }

  let id = accountId;
  if (!id && login) {
    const { data } = await sb
      .from("accounts")
      .select("id")
      .eq("login", login)
      .maybeSingle();
    id = data?.id;
  }

  if (!id) {
    return NextResponse.json({ error: "account not found" }, { status: 404 });
  }

  const { data, error } = await sb
    .from("account_settings")
    .upsert(
      {
        account_id: id,
        daily_target_percent: percent,
        updated_at: new Date().toISOString(),
      },
      { onConflict: "account_id" }
    )
    .select("*")
    .single();

  if (error) {
    return NextResponse.json({ error: error.message }, { status: 500 });
  }

  return NextResponse.json({ ok: true, mode: "live", settings: data });
}
