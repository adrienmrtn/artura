-- Special offers shown in the app (first one: the Christmas offer, −50 % without free trial).
-- The app reads the enabled rows at launch and decides on the phone who sees the offer, and when.
-- Edit the rows in the Supabase dashboard (Table Editor → promo_campaigns): no app update needed.
--
-- Who:  platforms, rollout_percent (a stable share of the devices), languages, countries
--       (App Store / Play country, ISO "FR", "US"…), offerings (RevenueCat offering of the visitor,
--       e.g. only the 29.99 group of a price test), min_app_version. Subscribers never see it.
--       null in a list = everyone.
-- When: starts_at / ends_at, and the moments in `triggers`:
--       'paywall_exit'  instead of the exit offer, when closing the onboarding paywall
--       'after_paywall' right after closing a paywall without subscribing (onboarding, plans, lessons)
--       'feed_scroll'   after `scroll_cards` paintings in the Today feed
--       'app_open'      `open_delay_seconds` after opening the app
-- How often: max_shows per device for this campaign, at least hours_between_shows apart.
-- What: ios_product_id / android_product_id, the subscription sold (its price is read from the store;
--       the struck price is the visitor's regular yearly plan).

create table if not exists public.promo_campaigns (
    id text primary key,
    enabled boolean not null default false,
    starts_at timestamptz,
    ends_at timestamptz,
    priority integer not null default 0,
    platforms text[] not null default array['ios', 'android'],
    ios_product_id text,
    android_product_id text,
    triggers text[] not null default array['after_paywall'],
    scroll_cards integer not null default 5 check (scroll_cards >= 1),
    open_delay_seconds integer not null default 20 check (open_delay_seconds >= 0),
    rollout_percent integer not null default 100 check (rollout_percent between 0 and 100),
    languages text[],
    countries text[],
    offerings text[],
    min_app_version text,
    max_shows integer not null default 1 check (max_shows >= 1),
    hours_between_shows integer not null default 24 check (hours_between_shows >= 0),
    note text,
    updated_at timestamptz not null default now(),
    constraint promo_triggers_known check (
        triggers <@ array['paywall_exit', 'after_paywall', 'feed_scroll', 'app_open']
    )
);

comment on table public.promo_campaigns is
    'Special offers (Christmas…). Read by the app at launch; edit a row to change who sees an offer and when. See the migration 20261219120000_promo_campaigns.sql for each column.';

create or replace function public.promo_campaigns_touch() returns trigger
language plpgsql set search_path = '' as $$
begin
    new.updated_at := now();
    return new;
end;
$$;

drop trigger if exists promo_campaigns_touch on public.promo_campaigns;
create trigger promo_campaigns_touch before update on public.promo_campaigns
    for each row execute function public.promo_campaigns_touch();

alter table public.promo_campaigns enable row level security;
grant select on public.promo_campaigns to anon, authenticated;
create policy "public read enabled" on public.promo_campaigns
    for select to anon, authenticated using (enabled);

-- What each campaign did, from the app's events (service role only: app_events is not readable by the app).
create or replace view public.promo_campaign_stats with (security_invoker = true) as
select
    properties ->> 'campaign' as campaign,
    properties ->> 'trigger' as trigger,
    count(*) filter (where name = 'promo_viewed') as views,
    count(distinct device_id) filter (where name = 'promo_viewed') as devices,
    count(*) filter (where name = 'promo_close_tapped') as close_taps,
    count(*) filter (where name = 'promo_kept') as kept_after_are_you_sure,
    count(*) filter (where name = 'promo_dismissed') as dismissed,
    count(*) filter (where name = 'promo_purchase_started') as purchases_started,
    count(*) filter (where name = 'promo_purchased') as purchases
from public.app_events
where name like 'promo\_%' and properties ? 'campaign'
group by 1, 2;

revoke all on public.promo_campaign_stats from anon, authenticated;

-- The Christmas offer: 14.99 a year, no free trial, from the 20th to the 26th of December (Paris time).
insert into public.promo_campaigns
    (id, enabled, starts_at, ends_at, ios_product_id, android_product_id, triggers, scroll_cards, note)
values
    ('xmas_2026', true, '2026-12-20 00:00:00+01', '2026-12-27 00:00:00+01',
     'Artura_yearly_1499_notrial', 'artura_yearly_1499_notrial',
     array['after_paywall', 'feed_scroll'], 5,
     'Offre de Noël −50 %, sans essai. Visible avec la version 2.7 et suivantes.')
on conflict (id) do nothing;
