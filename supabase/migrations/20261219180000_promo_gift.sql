-- The gift to tap before the offer: "You have a gift!", tapped gift_taps times, it opens in a burst of
-- confetti and the offer slides up. 0 = no gift, the offer opens directly.
-- after_onboarding_delay_seconds: once the onboarding paywall is closed without subscribing, the gift
-- appears after this many seconds in the app (trigger after_paywall).
alter table public.promo_campaigns
    add column if not exists gift_taps integer not null default 3 check (gift_taps between 0 and 10),
    add column if not exists after_onboarding_delay_seconds integer not null default 5
        check (after_onboarding_delay_seconds between 0 and 600);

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
    count(*) filter (where name = 'promo_reopened') as reopened_from_pill,
    count(*) filter (where name = 'promo_gift_viewed') as gifts_shown,
    count(*) filter (where name = 'promo_gift_opened') as gifts_opened
from public.app_events
where name like 'promo\_%' and properties ? 'campaign'
group by 1, 2;

revoke all on public.promo_campaign_stats from anon, authenticated;
