-- The Christmas offer starts now (19 Dec, 18:13 UTC) instead of 20 Dec.
update public.promo_campaigns set starts_at = '2026-12-19 18:12:59+00' where id = 'xmas_2026';
