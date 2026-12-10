-- =====================================================================
-- RawatBareng: akun demo
--
-- Jalankan SETELAH semua file di supabase/migrations, lewat SQL Editor.
-- Aman dijalankan ulang (yang sudah ada tidak diduplikasi).
--
-- Semua kata sandi: demo123
--   pasien@demo.com    Ibu Siti Aminah   pasien   kode SITI24
--   budi@demo.com      Pak Budi Santoso  pasien   kode BUDI24
--   keluarga@demo.com  Rina Wulandari    keluarga (tertaut ke Siti & Budi)
--   dimas@demo.com     Dimas Pratama     keluarga (masih menunggu persetujuan Siti)
--   klinik@demo.com    Petugas Klinik    klinik   (Klinik Sehat Bersama, memantau Siti & Budi)
--   dewi@demo.com      Ibu Dewi Lestari  pasien   kode DEWI24 (belum tertaut ke klinik;
--                      untuk mencoba "Tambah pasien" di dashboard klinik)
--
-- ID-nya tetap, sama dengan lib/data/demo_ids.dart, supaya data contoh di
-- aplikasi cocok dengan akun ini.
-- =====================================================================

-- 1. Akun login (Supabase Auth). Trigger handle_new_user otomatis membuat
--    baris di public.profiles.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, email_change, email_change_token_new, recovery_token
)
select
  '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
  extensions.crypt('demo123', extensions.gen_salt('bf')), now(),
  '{"provider": "email", "providers": ["email"]}',
  jsonb_build_object('name', u.name, 'role', u.role),
  now(), now(), '', '', '', ''
from (values
  ('00000000-0000-4000-8000-000000000001'::uuid, 'pasien@demo.com',   'Ibu Siti Aminah',  'pasien'),
  ('00000000-0000-4000-8000-000000000002'::uuid, 'budi@demo.com',     'Pak Budi Santoso', 'pasien'),
  ('00000000-0000-4000-8000-000000000003'::uuid, 'keluarga@demo.com', 'Rina Wulandari',   'keluarga'),
  ('00000000-0000-4000-8000-000000000004'::uuid, 'dimas@demo.com',    'Dimas Pratama',    'keluarga'),
  ('00000000-0000-4000-8000-000000000005'::uuid, 'klinik@demo.com',   'Petugas Klinik',   'keluarga'),
  ('00000000-0000-4000-8000-000000000006'::uuid, 'dewi@demo.com',     'Ibu Dewi Lestari', 'pasien')
) as u (id, email, name, role)
on conflict (id) do nothing;

insert into auth.identities (
  id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at
)
select gen_random_uuid(), u.id, u.id::text,
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       'email', now(), now(), now()
from auth.users u
where u.id in (
  '00000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000002',
  '00000000-0000-4000-8000-000000000003', '00000000-0000-4000-8000-000000000004',
  '00000000-0000-4000-8000-000000000005', '00000000-0000-4000-8000-000000000006'
)
and not exists (
  select 1 from auth.identities i where i.user_id = u.id and i.provider = 'email'
);

-- 2. Kode undangan tetap supaya mudah diingat saat demo.
update public.profiles set invite_code = 'SITI24' where id = '00000000-0000-4000-8000-000000000001';
update public.profiles set invite_code = 'BUDI24' where id = '00000000-0000-4000-8000-000000000002';
update public.profiles set invite_code = 'DEWI24' where id = '00000000-0000-4000-8000-000000000006';

-- 3. Tautan keluarga.
insert into public.family_links (patient_id, family_id, status) values
  ('00000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000003', 'disetujui'),
  ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003', 'disetujui'),
  ('00000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000004', 'menunggu')
on conflict do nothing;

-- 4. Klinik demo beserta petugas dan pasiennya. Ibu Dewi sengaja tidak
--    tertaut: petugas bisa mencobanya lewat "Tambah pasien" (kode DEWI24),
--    lalu Ibu Dewi menyetujui dari "Klinik saya" di HP.
insert into public.clinics (id, name, address) values
  ('00000000-0000-4000-8000-0000000000c1', 'Klinik Sehat Bersama', 'Jl. Contoh No. 1')
on conflict do nothing;

update public.profiles set role = 'klinik', invite_code = null
where id = '00000000-0000-4000-8000-000000000005';

insert into public.clinic_members (clinic_id, user_id) values
  ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-000000000005')
on conflict do nothing;

insert into public.clinic_patients (clinic_id, patient_id, status, requested_by, approved_at) values
  ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-000000000001', 'disetujui', '00000000-0000-4000-8000-000000000005', now()),
  ('00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-000000000002', 'disetujui', '00000000-0000-4000-8000-000000000005', now())
on conflict do nothing;

-- 5. Jadwal obat (D2). ID jadwal dan ID obat sama dengan data contoh stok
--    (D5) dan catat minum (D4) di aplikasi, supaya langsung tersambung.
--    Tanggal dihitung dari hari seed dijalankan; jalankan ulang file ini
--    tidak mengubah jadwal yang sudah ada.
insert into public.medication_schedules (
  id, patient_id, medicine_id, medicine_name, strength, dose_amount, dose_unit,
  times, start_date, end_date, instruction, note
) values
  ('sch-siti-amlo', '00000000-0000-4000-8000-000000000001', 'med-amlodipin', 'Amlodipin', '5 mg', 1, 'tablet',
   '[{"hour": 7, "minute": 0}]', current_date - 30, current_date + 60, 'Sesudah makan', 'Obat tensi'),
  ('sch-siti-metformin', '00000000-0000-4000-8000-000000000001', 'med-metformin', 'Metformin', '500 mg', 1, 'tablet',
   '[{"hour": 7, "minute": 0}, {"hour": 19, "minute": 0}]', current_date - 30, current_date + 60, 'Sesudah makan', 'Obat gula darah'),
  ('sch-budi-glimepirid', '00000000-0000-4000-8000-000000000002', 'med-glimepirid', 'Glimepirid', '2 mg', 1, 'tablet',
   '[{"hour": 8, "minute": 0}]', current_date - 14, current_date + 30, 'Sebelum makan', 'Diminum sebelum sarapan'),
  ('sch-dewi-captopril', '00000000-0000-4000-8000-000000000006', 'med-captopril', 'Captopril', '12,5 mg', 1, 'tablet',
   '[{"hour": 6, "minute": 0}, {"hour": 18, "minute": 0}]', current_date - 21, current_date + 40, 'Sebelum makan', 'Obat tensi')
on conflict (id) do nothing;

-- 6. Riwayat minum 7 hari terakhir (D4) supaya dashboard keluarga dan
--    klinik langsung berisi. Sebagian besar diminum, sebagian dilewati, dan
--    sebagian sengaja tidak dicatat (tampil "terlewat"). Dosis yang jamnya
--    belum lewat 1 jam dibiarkan untuk dijawab sendiri.
--    Jam di jadwal dianggap WIB (Asia/Jakarta), sama seperti doseKey di HP:
--    '<id jadwal>|yyyy-mm-dd|HH:mm'.
with doses as (
  select
    s.patient_id,
    s.id || '|' || to_char(d.day, 'YYYY-MM-DD') || '|'
         || to_char(make_time((t ->> 'hour')::int, (t ->> 'minute')::int, 0), 'HH24:MI') as dose_key,
    (d.day + make_time((t ->> 'hour')::int, (t ->> 'minute')::int, 0)) at time zone 'Asia/Jakarta' as due_at
  from public.medication_schedules s
  cross join lateral (
    select g::date as day
    from generate_series(
      (now() at time zone 'Asia/Jakarta')::date - 6,
      (now() at time zone 'Asia/Jakarta')::date,
      interval '1 day'
    ) g
  ) d
  cross join jsonb_array_elements(s.times) t
  where s.id in ('sch-siti-amlo', 'sch-siti-metformin', 'sch-budi-glimepirid', 'sch-dewi-captopril')
    and d.day between s.start_date and s.end_date
),
numbered as (
  select *, row_number() over (order by due_at, dose_key) as n
  from doses
  where due_at + interval '1 hour' <= now()
)
insert into public.dose_logs (patient_id, dose_key, status, answered_at)
select patient_id, dose_key,
       case when n % 10 = 0 then 'dilewati'::public.dose_status else 'sudah'::public.dose_status end,
       due_at + make_interval(mins => (2 + n % 9)::int)
from numbered
where n % 7 <> 0
on conflict (patient_id, dose_key) do nothing;

-- 7. Catatan kesehatan (D7): tensi pagi Ibu Siti 7 hari, gula darah, keluhan,
--    beberapa catatan Pak Budi, dan tensi Ibu Dewi. Jam dalam WIB; catatan
--    yang jamnya belum tiba hari ini tidak dibuat.
insert into public.health_records (id, patient_id, type, recorded_at, systolic, diastolic, sugar, note)
select id, patient_id, type, recorded_at, systolic, diastolic, sugar, note
from (
  select
    v.id,
    v.patient_id::uuid as patient_id,
    v.type::public.record_type as type,
    ((now() at time zone 'Asia/Jakarta')::date - v.days_ago + v.at_time) at time zone 'Asia/Jakarta' as recorded_at,
    v.systolic, v.diastolic, v.sugar, v.note
  from (values
    ('r-siti-t0', '00000000-0000-4000-8000-000000000001', 'tensi', 6, time '07:15', 138::int, 88::int, null::int, ''),
    ('r-siti-t1', '00000000-0000-4000-8000-000000000001', 'tensi', 5, time '07:15', 142, 90, null, ''),
    ('r-siti-t2', '00000000-0000-4000-8000-000000000001', 'tensi', 4, time '07:15', 135, 85, null, ''),
    ('r-siti-t3', '00000000-0000-4000-8000-000000000001', 'tensi', 3, time '07:15', 150, 95, null, ''),
    ('r-siti-t4', '00000000-0000-4000-8000-000000000001', 'tensi', 2, time '07:15', 146, 92, null, ''),
    ('r-siti-t5', '00000000-0000-4000-8000-000000000001', 'tensi', 1, time '07:15', 136, 86, null, ''),
    ('r-siti-t6', '00000000-0000-4000-8000-000000000001', 'tensi', 0, time '07:15', 140, 90, null, ''),
    ('r-siti-g1', '00000000-0000-4000-8000-000000000001', 'gulaDarah', 5, time '06:30', null, null, 115, 'Gula darah puasa'),
    ('r-siti-g2', '00000000-0000-4000-8000-000000000001', 'gulaDarah', 0, time '06:30', null, null, 120, 'Gula darah puasa'),
    ('r-siti-k1', '00000000-0000-4000-8000-000000000001', 'keluhan', 3, time '08:00', null, null, null, 'Agak pusing setelah bangun tidur'),
    ('r-siti-k2', '00000000-0000-4000-8000-000000000001', 'keluhan', 1, time '17:30', null, null, null, 'Kaki sedikit bengkak di sore hari'),
    ('r-budi-t1', '00000000-0000-4000-8000-000000000002', 'tensi', 2, time '07:00', 128, 82, null, ''),
    ('r-budi-t2', '00000000-0000-4000-8000-000000000002', 'tensi', 0, time '07:00', 125, 80, null, ''),
    ('r-budi-g1', '00000000-0000-4000-8000-000000000002', 'gulaDarah', 1, time '12:30', null, null, 182, 'Dua jam setelah makan siang'),
    ('r-dewi-t1', '00000000-0000-4000-8000-000000000006', 'tensi', 4, time '06:30', 134, 86, null, ''),
    ('r-dewi-t2', '00000000-0000-4000-8000-000000000006', 'tensi', 2, time '06:30', 130, 84, null, ''),
    ('r-dewi-t3', '00000000-0000-4000-8000-000000000006', 'tensi', 0, time '06:30', 128, 82, null, '')
  ) as v (id, patient_id, type, days_ago, at_time, systolic, diastolic, sugar, note)
) as r
where r.recorded_at <= now()
on conflict (id) do nothing;

-- 8. Jadwal kontrol (D6). Tanggal dihitung dari hari ini (WIB). Satu jadwal
--    dibuat oleh Klinik Sehat Bersama, supaya tampil "Dijadwalkan oleh ..."
--    di HP Ibu Siti dan keluarganya.
insert into public.control_visits (
  id, patient_id, visit_at, place, doctor, note, referral_ready, done, clinic_id, created_by
)
select v.id, v.patient_id::uuid,
       ((now() at time zone 'Asia/Jakarta')::date + v.in_days)::timestamp at time zone 'Asia/Jakarta',
       v.place, v.doctor, v.note, v.referral_ready, v.done, v.clinic_id::uuid, v.created_by::uuid
from (values
  ('k1', '00000000-0000-4000-8000-000000000001', 6, 'RSUD Kota', 'Poli Penyakit Dalam · dr. Hendra',
   'Bawa buku kontrol dan hasil lab terakhir', false, false, null, '00000000-0000-4000-8000-000000000001'),
  ('k2', '00000000-0000-4000-8000-000000000001', -24, 'RSUD Kota', 'Poli Penyakit Dalam · dr. Hendra',
   '', true, true, null, '00000000-0000-4000-8000-000000000001'),
  ('k3', '00000000-0000-4000-8000-000000000002', 20, 'Puskesmas Sukamaju', 'Poli Umum',
   '', false, false, null, '00000000-0000-4000-8000-000000000002'),
  ('k-klinik-1', '00000000-0000-4000-8000-000000000001', 13, 'Klinik Sehat Bersama', 'dr. Ayu · Poli Penyakit Dalam',
   'Cek HbA1c, puasa 8 jam sebelumnya', false, false,
   '00000000-0000-4000-8000-0000000000c1', '00000000-0000-4000-8000-000000000005')
) as v (id, patient_id, in_days, place, doctor, note, referral_ready, done, clinic_id, created_by)
on conflict (id) do nothing;
