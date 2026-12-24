-- AI-3 Ringkasan 7 hari terakhir.
--
-- Periode ringkasan sekarang 7 hari terakhir sampai kemarin dan bergeser
-- setiap hari, bukan lagi minggu kalender Senin–Minggu. Karena itu
-- week_start boleh hari apa saja. Lamanya tetap 7 hari dan tetap satu
-- ringkasan per pasien per week_start.
--
-- Ringkasan lama tidak berubah. Aman dijalankan ulang.

do $$
declare
  aturan text;
begin
  -- Dicari dari isinya karena nama constraint dibuat otomatis oleh Postgres.
  for aturan in
    select conname
    from pg_constraint
    where conrelid = 'public.weekly_summaries'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%isodow%'
  loop
    execute format('alter table public.weekly_summaries drop constraint %I', aturan);
  end loop;
end
$$;

comment on column public.weekly_summaries.week_start is 'Hari pertama dari 7 hari yang diringkas';
comment on column public.weekly_summaries.week_end is 'Hari terakhir yang diringkas (week_start + 6)';
