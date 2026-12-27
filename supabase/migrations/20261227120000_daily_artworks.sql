-- Calendar of the artwork of the day: one row per date, read by the app (feed, Training tab) and passed on
-- to the iPhone widget, so both always show the same painting.
-- Edit the rows in the Supabase dashboard (Table Editor → daily_artworks): no app update needed. Phones get
-- a change within a few hours, when the app is opened.
--
-- artwork_slug:  the artwork of that date.
-- fallback_slug: shown instead in the languages where the lesson of artwork_slug is not translated yet
--                (the app only shows translated lessons). To show one artwork to everybody on a date, put
--                in artwork_slug one that is translated: fallback_slug is then not used.
--
-- A date without a row is not an error: the app then falls back to its own rule (same as before the calendar).

create table if not exists public.daily_artworks (
  day date primary key,
  artwork_slug text not null references public.artworks(slug) on delete cascade,
  fallback_slug text references public.artworks(slug) on delete set null,
  note text
);
create index if not exists daily_artworks_artwork_idx on public.daily_artworks(artwork_slug);
create index if not exists daily_artworks_fallback_idx on public.daily_artworks(fallback_slug);

alter table public.daily_artworks enable row level security;
drop policy if exists "public read" on public.daily_artworks;
create policy "public read" on public.daily_artworks for select to anon, authenticated using (true);
revoke all on public.daily_artworks from anon, authenticated;
grant select on public.daily_artworks to anon, authenticated;

create schema if not exists private;

-- FNV-1a, 64 bits: the shuffle the app uses for its own rule (ContentStore.stableHash).
create or replace function private.stable_hash(p_text text)
returns numeric language plpgsql immutable set search_path = '' as $$
declare
  h numeric := 14695981039346656037;
  bytes bytea := convert_to(p_text, 'UTF8');
  low int;
begin
  for i in 0 .. length(bytes) - 1 loop
    low := mod(h, 256)::int;
    h := mod((h - low + (low # get_byte(bytes, i))) * 1099511628211, 18446744073709551616);
  end loop;
  return h;
end $$;

-- Fills the calendar up to a date, without touching the dates already there:
--   select private.fill_daily_artworks('2029-12-31');
-- Each new date gets the artwork shown longest ago, those never shown first. Artworks never shown follow
-- the order of the app's own rule, so the calendar starts where the app was.
create or replace function private.fill_daily_artworks(p_until date, p_from date default current_date)
returns int language plpgsql set search_path = '' as $$
declare
  everything text[];
  translated text[];
  d date;
  n int;
  added int := 0;
  main text;
  other text;
begin
  select array_agg(l.artwork_slug order by private.stable_hash(l.artwork_slug)) into everything
  from public.lessons l where l.status = 'published';

  -- The artworks available in the most languages (today: the same 100 in every language).
  with counts as (
    select t.artwork_slug, count(*) as languages
    from public.lesson_translations t
    join public.lessons l on l.artwork_slug = t.artwork_slug and l.status = 'published'
    where t.status = 'published'
    group by t.artwork_slug
  )
  select array_agg(c.artwork_slug order by private.stable_hash(c.artwork_slug)) into translated
  from counts c where c.languages = (select max(languages) from counts);

  for d in select g::date from generate_series(p_from, p_until, interval '1 day') g loop
    continue when exists (select 1 from public.daily_artworks where day = d);
    n := d - date '0001-01-01' + 1;  -- same day number as the app (DailyRule.dayNumber)

    select a.slug into main
    from unnest(everything) with ordinality as a(slug, position)
    left join lateral (
      select max(c.day) as day from public.daily_artworks c where c.artwork_slug = a.slug and c.day < d
    ) last on true
    order by last.day nulls first, mod(a.position - 1 - mod(n, cardinality(everything)) + cardinality(everything), cardinality(everything))
    limit 1;

    select a.slug into other
    from unnest(translated) with ordinality as a(slug, position)
    left join lateral (
      select max(c.day) as day from public.daily_artworks c where c.fallback_slug = a.slug and c.day < d
    ) last on true
    order by last.day nulls first, mod(a.position - 1 - mod(n, cardinality(translated)) + cardinality(translated), cardinality(translated))
    limit 1;

    insert into public.daily_artworks(day, artwork_slug, fallback_slug) values (d, main, other);
    added := added + 1;
  end loop;
  return added;
end $$;

revoke all on function private.stable_hash(text) from public;
revoke all on function private.fill_daily_artworks(date, date) from public;

-- One full turn of the 560 artworks.
select private.fill_daily_artworks(date '2026-12-27' + 559, date '2026-12-27');
