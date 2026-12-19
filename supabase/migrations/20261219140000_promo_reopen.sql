-- After "No thanks", the offer stays open for reopen_minutes: a red pill with a countdown in the app
-- reopens it ("🎁 −50 % · 59:12"). 0 = gone at once.
alter table public.promo_campaigns
    add column if not exists reopen_minutes integer not null default 60 check (reopen_minutes >= 0);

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
    count(*) filter (where name = 'promo_purchased') as purchases,
    count(*) filter (where name = 'promo_reopened') as reopened_from_pill
from public.app_events
where name like 'promo\_%' and properties ? 'campaign'
group by 1, 2;

revoke all on public.promo_campaign_stats from anon, authenticated;
