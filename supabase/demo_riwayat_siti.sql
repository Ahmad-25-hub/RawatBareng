-- =====================================================================
-- RawatBareng: melengkapi riwayat akun DEMO Ibu Siti (pasien@demo.com)
--
-- Mengisi hari yang kosong dalam 14 hari terakhir sampai kemarin, supaya
-- ringkasan AI dan kepatuhan tidak 0% saat demo. Jalankan lewat SQL Editor
-- SEBELUM membuka aplikasi di hari demo, karena ringkasan hari itu disimpan
-- permanen begitu dibuat.
--
-- - Hanya hari yang belum punya catatan minum sama sekali yang diisi.
--   Catatan yang sudah ada tidak diubah, jadi aman dijalankan ulang.
-- - Polanya: pagi hampir selalu diminum, obat malam kadang terlewat di
--   akhir pekan dan hari Rabu (kepatuhan sekitar 85-90%).
-- - Tensi dan gula darah ikut diisi beberapa hari sekali (id "demo-siti-...").
--
-- Hanya untuk data demo. Jangan dipakai untuk pasien sungguhan.
-- =====================================================================

with siti as (
  select '00000000-0000-4000-8000-000000000001'::uuid as id
),
hari_kosong as (
  select g::date as hari, extract(isodow from g)::int as dow,
         extract(week from g)::int % 3 as geser
  from generate_series(
    (now() at time zone 'Asia/Jakarta')::date - 14,
    (now() at time zone 'Asia/Jakarta')::date - 1,
    interval '1 day'
  ) g
  where not exists (
    select 1 from public.dose_logs l, siti
    where l.patient_id = siti.id
      and split_part(l.dose_key, '|', 2) = to_char(g, 'YYYY-MM-DD')
  )
),
dosis as (
  select s.patient_id, h.hari, h.dow, j.jam,
         s.id || '|' || to_char(h.hari, 'YYYY-MM-DD') || '|' || to_char(j.jam, 'HH24:MI') as dose_key,
         -- Urutan obat di jam yang sama; Metformin selalu nomor 1 di malam hari.
         row_number() over (
           partition by h.hari, j.jam
           order by (s.id = 'sch-siti-metformin') desc, s.id
         ) as urutan
  from public.medication_schedules s
  join siti on siti.id = s.patient_id
  join hari_kosong h on h.hari between s.start_date and s.end_date
  cross join lateral (
    select make_time((t ->> 'hour')::int, (t ->> 'minute')::int, 0) as jam
    from jsonb_array_elements(s.times) t
  ) j
),
isi_dosis as (
  insert into public.dose_logs (patient_id, dose_key, status, answered_at)
  select patient_id, dose_key,
         -- Minggu malam: satu obat sengaja dilewati.
         case when dow = 7 and jam >= time '17:00' and urutan = 2
              then 'dilewati'::public.dose_status else 'sudah'::public.dose_status end,
         (hari + jam) at time zone 'Asia/Jakarta'
           -- 2-24 menit setelah jamnya, berbeda tiap hari; obat berikutnya semenit kemudian.
           + make_interval(mins => (2 + abs(hashtext(hari::text || jam::text)) % 22 + urutan)::int)
  from dosis
  -- Tidak dicatat = tampil "terlewat": Sabtu malam semua, Rabu malam satu obat.
  where not (dow = 6 and jam >= time '17:00')
    and not (dow = 3 and jam >= time '17:00' and urutan = 1)
  on conflict (patient_id, dose_key) do nothing
  returning 1
),
isi_catatan as (
  insert into public.health_records (id, patient_id, type, recorded_at, systolic, diastolic, sugar, note)
  select 'demo-siti-' || c.tipe || '-' || to_char(h.hari, 'YYYYMMDD'), siti.id,
         c.tipe::public.record_type,
         (h.hari + c.jam) at time zone 'Asia/Jakarta',
         -- Digeser sedikit tiap minggu supaya angkanya tidak berulang persis.
         c.atas + h.geser * 2, c.bawah + h.geser, c.gula + h.geser * 3, c.catatan
  from hari_kosong h
  cross join siti
  join (values
    (1, 'tensi',     time '07:20', 134::int, 85::int, null::int, ''),
    (3, 'tensi',     time '07:25', 137,      86,      null,      ''),
    (5, 'tensi',     time '07:15', 132,      84,      null,      ''),
    (7, 'tensi',     time '07:35', 141,      89,      null,      ''),
    (1, 'gulaDarah', time '06:30', null,     null,    118,       'Gula darah puasa')
  ) as c (dow, tipe, jam, atas, bawah, gula, catatan) on c.dow = h.dow
  where not exists (
    select 1 from public.health_records r
    where r.patient_id = siti.id
      and r.type = c.tipe::public.record_type
      and (r.recorded_at at time zone 'Asia/Jakarta')::date = h.hari
  )
  on conflict (id) do nothing
  returning 1
)
select (select count(*) from hari_kosong) as hari_diisi,
       (select count(*) from isi_dosis)   as catatan_minum,
       (select count(*) from isi_catatan) as catatan_kesehatan;
