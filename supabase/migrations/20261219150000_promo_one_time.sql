-- One-time offer: once closed, it is gone (no reopening pill). reopen_minutes stays available, off by default.
alter table public.promo_campaigns alter column reopen_minutes set default 0;
update public.promo_campaigns set reopen_minutes = 0 where id = 'xmas_2026';
