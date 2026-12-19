-- The Christmas offer has no end date: it stays on until disabled (enabled = false).
update public.promo_campaigns set ends_at = null where id = 'xmas_2026';
