-- Trading Journey Dashboard schema
-- Run in Supabase SQL Editor, then enable Realtime on the listed tables.

create extension if not exists "pgcrypto";

-- Accounts synced from MT5
create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(),
  login text not null unique,
  name text,
  currency text not null default 'USD',
  balance numeric(18, 2) not null default 0,
  equity numeric(18, 2) not null default 0,
  floating numeric(18, 2) not null default 0,
  broker text,
  server_name text,
  last_sync_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Per-account dashboard settings
create table if not exists public.account_settings (
  account_id uuid primary key references public.accounts(id) on delete cascade,
  daily_target_percent numeric(8, 2) not null default 5.0,
  percent_step numeric(8, 2) not null default 0.5,
  use_fixed_balance boolean not null default false,
  fixed_balance numeric(18, 2) not null default 0,
  breakeven_epsilon numeric(12, 4) not null default 0.01,
  updated_at timestamptz not null default now()
);

-- Closed deals / order exits from MT5 HistoryDeals
create table if not exists public.deals (
  id uuid primary key default gen_random_uuid(),
  account_id uuid not null references public.accounts(id) on delete cascade,
  ticket bigint not null,
  position_id bigint,
  symbol text not null,
  magic bigint not null default 0,
  deal_type text not null check (deal_type in ('buy', 'sell')),
  entry_type text not null default 'out' check (entry_type in ('in', 'out', 'inout', 'out_by')),
  volume numeric(14, 4) not null default 0,
  price numeric(18, 8) not null default 0,
  profit numeric(18, 4) not null default 0,
  commission numeric(18, 4) not null default 0,
  swap numeric(18, 4) not null default 0,
  net_pnl numeric(18, 4) generated always as (profit + commission + swap) stored,
  closed_at timestamptz not null,
  comment text,
  created_at timestamptz not null default now(),
  unique (account_id, ticket)
);

create index if not exists deals_account_closed_at_idx
  on public.deals (account_id, closed_at desc);

create index if not exists deals_account_symbol_idx
  on public.deals (account_id, symbol);

-- Balance growth snapshots (realtime chart)
create table if not exists public.balance_snapshots (
  id uuid primary key default gen_random_uuid(),
  account_id uuid not null references public.accounts(id) on delete cascade,
  balance numeric(18, 2) not null,
  equity numeric(18, 2) not null,
  captured_at timestamptz not null default now()
);

create index if not exists balance_snapshots_account_time_idx
  on public.balance_snapshots (account_id, captured_at desc);

-- Daily rollups (optional cache; app can also compute from deals)
create table if not exists public.daily_summaries (
  id uuid primary key default gen_random_uuid(),
  account_id uuid not null references public.accounts(id) on delete cascade,
  trade_date date not null,
  realized_pnl numeric(18, 4) not null default 0,
  trades_count integer not null default 0,
  wins integer not null default 0,
  losses integer not null default 0,
  updated_at timestamptz not null default now(),
  unique (account_id, trade_date)
);

-- updated_at helper
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists accounts_set_updated_at on public.accounts;
create trigger accounts_set_updated_at
before update on public.accounts
for each row execute function public.set_updated_at();

drop trigger if exists account_settings_set_updated_at on public.account_settings;
create trigger account_settings_set_updated_at
before update on public.account_settings
for each row execute function public.set_updated_at();

-- Realtime (idempotent: ignore if already added)
do $$
begin
  begin
    alter publication supabase_realtime add table public.accounts;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.deals;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.balance_snapshots;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.account_settings;
  exception when duplicate_object then null;
  end;
  begin
    alter publication supabase_realtime add table public.daily_summaries;
  exception when duplicate_object then null;
  end;
end $$;

-- Dev-friendly policies (tighten for production with auth)
alter table public.accounts enable row level security;
alter table public.account_settings enable row level security;
alter table public.deals enable row level security;
alter table public.balance_snapshots enable row level security;
alter table public.daily_summaries enable row level security;

drop policy if exists "public read accounts" on public.accounts;
drop policy if exists "public read settings" on public.account_settings;
drop policy if exists "public read deals" on public.deals;
drop policy if exists "public read snapshots" on public.balance_snapshots;
drop policy if exists "public read daily" on public.daily_summaries;

create policy "public read accounts" on public.accounts for select using (true);
create policy "public read settings" on public.account_settings for select using (true);
create policy "public read deals" on public.deals for select using (true);
create policy "public read snapshots" on public.balance_snapshots for select using (true);
create policy "public read daily" on public.daily_summaries for select using (true);

-- Writes go through service role (API routes) — no anon write policies by default.
