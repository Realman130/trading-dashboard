-- Allow balance / non-trade cashflow deals for equity curve
alter table public.deals drop constraint if exists deals_deal_type_check;
alter table public.deals
  add constraint deals_deal_type_check
  check (deal_type in (
    'buy', 'sell', 'balance', 'credit', 'charge',
    'correction', 'bonus', 'commission', 'other'
  ));
