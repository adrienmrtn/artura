-- The Christmas gift appears 4 s after arriving in the app (app_open), instead of after 5 paintings in the feed.
update public.promo_campaigns
set triggers = array['after_paywall', 'app_open'], open_delay_seconds = 4, after_onboarding_delay_seconds = 4
where id = 'xmas_2026';
