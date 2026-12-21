-- AI-4 Laporan untuk dokter.
--
-- Mulai H-3 sebelum kontrol, aplikasi menyiapkan laporan satu halaman dari
-- catatan sejak kontrol terakhir (paling lama 30 hari): kepatuhan, tren
-- tensi atau gula darah, keluhan, dan pertanyaan untuk dokter. Laporan
-- disimpan di sini supaya tidak dibuat ulang setiap kali dibuka; pasien atau
-- keluarga bisa memperbaruinya dengan catatan terbaru.
--
-- Pasien dan keluarga bisa menambahkan pertanyaan untuk dokter sebelum
-- kontrol (doctor_questions). Pertanyaan yang ditambahkan setelah laporan
-- dibuat tampil sebagai "Pertanyaan tambahan".
--
-- Jika jadwal kontrol atau akun pasien dihapus, laporan dan pertanyaannya
-- ikut terhapus.

create table public.doctor_reports (
  control_id   text primary key references public.control_visits (id) on delete cascade,
  patient_id   uuid not null references public.profiles (id) on delete cascade,
  period_start date not null,
  period_end   date not null,
  doses_taken  int  not null check (doses_taken >= 0),
  doses_total  int  not null check (doses_total >= doses_taken),
  -- Teks AI (adherence_text, trend_text, complaints, questions), daftar obat,
  -- dan angka tensi/gula darah yang dihitung aplikasi. Lihat DoctorReport.toRow.
  content      jsonb not null check (jsonb_typeof(content) = 'object'),
  created_by   uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  check (period_end >= period_start and period_end - period_start <= 186)
);

create trigger touch_doctor_reports before update on public.doctor_reports
  for each row execute function public.touch_updated_at();

create table public.doctor_questions (
  id          text primary key default gen_random_uuid()::text,
  control_id  text not null references public.control_visits (id) on delete cascade,
  patient_id  uuid not null references public.profiles (id) on delete cascade,
  question    text not null check (length(trim(question)) between 1 and 300),
  created_by  uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at  timestamptz not null default now()
);

create index doctor_questions_control_idx on public.doctor_questions (control_id, created_at);

-- Jadwal kontrol itu milik pasien yang sama.
create or replace function public.is_control_of(p_control text, p_patient uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.control_visits
    where id = p_control and patient_id = p_patient
  );
$$;

alter table public.doctor_reports enable row level security;
alter table public.doctor_questions enable row level security;

-- Dibaca pasien, keluarga, dan klinik yang boleh melihat data pasien itu.
create policy "lihat laporan dokter" on public.doctor_reports
  for select to authenticated
  using (public.can_view_patient(patient_id));

create policy "pasien atau keluarga buat laporan dokter" on public.doctor_reports
  for insert to authenticated
  with check (
    (patient_id = (select auth.uid()) or public.is_family_of(patient_id))
    and created_by = (select auth.uid())
    and public.is_control_of(control_id, patient_id)
  );

-- Memperbarui laporan dengan catatan terbaru. Kontrol dan pasien tidak bisa diganti.
create policy "pasien atau keluarga perbarui laporan dokter" on public.doctor_reports
  for update to authenticated
  using (patient_id = (select auth.uid()) or public.is_family_of(patient_id))
  with check (
    (patient_id = (select auth.uid()) or public.is_family_of(patient_id))
    and public.is_control_of(control_id, patient_id)
  );

create policy "lihat pertanyaan untuk dokter" on public.doctor_questions
  for select to authenticated
  using (public.can_view_patient(patient_id));

create policy "pasien atau keluarga tambah pertanyaan" on public.doctor_questions
  for insert to authenticated
  with check (
    (patient_id = (select auth.uid()) or public.is_family_of(patient_id))
    and created_by = (select auth.uid())
    and public.is_control_of(control_id, patient_id)
  );

-- Penulisnya sendiri, atau pasien, boleh menghapus pertanyaan.
create policy "hapus pertanyaan sendiri" on public.doctor_questions
  for delete to authenticated
  using (created_by = (select auth.uid()) or patient_id = (select auth.uid()));
