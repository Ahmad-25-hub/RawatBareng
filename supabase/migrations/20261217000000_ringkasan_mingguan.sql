-- AI-3 Ringkasan mingguan.
--
-- Ringkasan dibuat AI sekali per pasien per minggu (Senin–Minggu), lalu
-- disimpan di sini supaya tidak dibuat ulang setiap kali dibuka. Yang
-- membuatnya adalah HP pasien atau HP keluarga yang pertama kali membuka
-- aplikasi setelah minggu itu selesai; HP lain tinggal membaca.
--
-- Angka (doses_taken, doses_total) dihitung aplikasi, bukan AI.
-- Ringkasan tidak bisa diubah setelah dibuat. Jika pasien menghapus akun,
-- ringkasannya ikut terhapus.

create table public.weekly_summaries (
  patient_id  uuid not null references public.profiles (id) on delete cascade,
  week_start  date not null,                        -- Senin
  week_end    date not null,                        -- Minggu
  summary     text not null check (length(trim(summary)) > 0),
  suggestions jsonb not null default '[]'::jsonb,   -- ["Majukan pengingat ...", ...]
  doses_taken int  not null check (doses_taken >= 0),
  doses_total int  not null check (doses_total >= doses_taken),
  needs_check jsonb not null default '[]'::jsonb,   -- peringatan angka dari Edge Function
  created_by  uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at  timestamptz not null default now(),
  primary key (patient_id, week_start),
  check (week_end = week_start + 6),
  check (extract(isodow from week_start) = 1),
  check (jsonb_typeof(suggestions) = 'array'),
  check (jsonb_typeof(needs_check) = 'array')
);

alter table public.weekly_summaries enable row level security;

-- Dibaca pasien, keluarga, dan klinik yang boleh melihat data pasien itu.
create policy "lihat ringkasan pasien" on public.weekly_summaries
  for select to authenticated
  using (public.can_view_patient(patient_id));

-- Dibuat oleh pasien sendiri atau keluarga yang sudah disetujui.
-- Tidak ada policy update/delete: ringkasan yang sudah ada tidak bisa ditimpa.
create policy "pasien atau keluarga buat ringkasan" on public.weekly_summaries
  for insert to authenticated
  with check (
    (patient_id = (select auth.uid()) or public.is_family_of(patient_id))
    and created_by = (select auth.uid())
  );
