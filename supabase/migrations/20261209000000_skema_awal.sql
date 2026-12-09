-- =====================================================================
-- RawatBareng: skema awal Supabase
--
-- Cara pakai: Supabase Dashboard → SQL Editor → tempel seluruh file ini →
-- Run. (Atau `supabase db push` jika memakai Supabase CLI.)
--
-- Isi:
--   1. Tipe enum (nilainya sama persis dengan enum di Dart, jadi
--      `Enum.values.byName(...)` tetap bisa dipakai)
--   2. Tabel akun: profiles, family_links, clinics, clinic_members,
--      clinic_patients
--   3. Tabel data pasien: medication_schedules (D2), medicine_stocks (D5),
--      dose_logs (D4), control_visits (D6), health_records (D7)
--   4. Fungsi bantu + Row Level Security (siapa boleh melihat apa)
--   5. RPC untuk penautan keluarga/klinik dan kode undangan
--   6. Trigger: profil dibuat otomatis saat daftar
--
-- Aturan akses:
--   - Pasien   : baca & tulis semua datanya sendiri.
--   - Keluarga : hanya BACA data pasien yang sudah menyetujuinya.
--   - Klinik   : BACA data pasien yang sudah menyetujui kliniknya, dan boleh
--                membuat/mengubah jadwal kontrol (D6) untuk pasien itu.
--   Data yang khusus satu HP (antrean notifikasi D3, mode lansia) tetap di
--   shared_preferences, tidak masuk ke sini.
--
-- Catatan waktu: kolom timestamptz. Dari Dart kirim
-- `waktu.toUtc().toIso8601String()` dan baca dengan
-- `DateTime.parse(teks).toLocal()`. Kolom `date` dikirim 'yyyy-mm-dd'.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Tipe
-- ---------------------------------------------------------------------

create type public.user_role   as enum ('pasien', 'keluarga', 'klinik');
create type public.link_status as enum ('menunggu', 'disetujui');
create type public.dose_status as enum ('belum', 'ditunda', 'sudah', 'dilewati', 'terlewat');
create type public.record_type as enum ('tensi', 'gulaDarah', 'keluhan');


-- ---------------------------------------------------------------------
-- 2. Akun dan penautan
-- ---------------------------------------------------------------------

-- Satu baris per akun. id = auth.users.id. Diisi otomatis oleh trigger
-- (bagian 6), aplikasi tidak perlu insert sendiri.
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  name        text not null check (length(trim(name)) > 0),
  email       text not null,
  role        public.user_role not null default 'pasien',
  invite_code text unique,              -- khusus pasien
  created_at  timestamptz not null default now()
);

-- Pasien ↔ keluarga (fitur D1).
create table public.family_links (
  patient_id uuid not null references public.profiles (id) on delete cascade,
  family_id  uuid not null references public.profiles (id) on delete cascade,
  status     public.link_status not null default 'menunggu',
  created_at timestamptz not null default now(),
  primary key (patient_id, family_id),
  check (patient_id <> family_id)
);

-- Rumah sakit / klinik. Dibuat admin lewat SQL (lihat contoh di akhir file).
create table public.clinics (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  address    text not null default '',
  created_at timestamptz not null default now()
);

-- Petugas yang bekerja di sebuah klinik (akun dengan role 'klinik').
create table public.clinic_members (
  clinic_id  uuid not null references public.clinics (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (clinic_id, user_id)
);

-- Pasien yang dipantau klinik. Klinik meminta dengan kode undangan pasien,
-- pasien yang menyetujui — sama seperti alur keluarga.
create table public.clinic_patients (
  clinic_id    uuid not null references public.clinics (id) on delete cascade,
  patient_id   uuid not null references public.profiles (id) on delete cascade,
  status       public.link_status not null default 'menunggu',
  requested_by uuid references public.profiles (id) on delete set null,
  created_at   timestamptz not null default now(),
  approved_at  timestamptz,
  primary key (clinic_id, patient_id)
);


-- ---------------------------------------------------------------------
-- 3. Data pasien
--
-- id bertipe text supaya ID yang sekarang dibuat aplikasi (mis.
-- 'stock-<pasien>-<obat>') tetap bisa dipakai. Jika aplikasi tidak
-- mengirim id, database membuatkan UUID.
-- ---------------------------------------------------------------------

-- D2 Jadwal obat.
create table public.medication_schedules (
  id            text primary key default gen_random_uuid()::text,
  patient_id    uuid not null references public.profiles (id) on delete cascade,
  medicine_id   text not null,
  medicine_name text not null,
  strength      text not null default '',
  dose_amount   int  not null default 1 check (dose_amount > 0),
  dose_unit     text not null default 'tablet',
  times         jsonb not null default '[]'::jsonb,  -- [{"hour":7,"minute":0}, ...]
  start_date    date not null,
  end_date      date not null,
  instruction   text not null default '',
  note          text not null default '',
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (end_date >= start_date),
  check (jsonb_typeof(times) = 'array')
);

-- D5 Stok obat. Satu baris per obat per pasien.
create table public.medicine_stocks (
  id            text primary key default gen_random_uuid()::text,
  patient_id    uuid not null references public.profiles (id) on delete cascade,
  medicine_id   text not null,
  medicine_name text not null,
  strength      text not null default '',
  quantity      int  not null default 0 check (quantity >= 0),
  unit          text not null default 'tablet',
  updated_at    timestamptz not null default now(),
  unique (patient_id, medicine_id)
);

-- D4 Catat minum. Satu baris per dosis; jawaban baru menimpa (upsert
-- dengan onConflict: 'patient_id,dose_key').
create table public.dose_logs (
  patient_id  uuid not null references public.profiles (id) on delete cascade,
  dose_key    text not null,   -- '<id jadwal>|yyyy-mm-dd|HH:mm', sama dengan D2/D3
  status      public.dose_status not null,
  answered_at timestamptz not null default now(),   -- DoseLog.time
  primary key (patient_id, dose_key)
);

-- D6 Jadwal kontrol. clinic_id terisi jika dibuat oleh klinik.
create table public.control_visits (
  id             text primary key default gen_random_uuid()::text,
  patient_id     uuid not null references public.profiles (id) on delete cascade,
  visit_at       timestamptz not null,               -- ControlVisit.date
  place          text not null,
  doctor         text not null default '',
  note           text not null default '',
  referral_ready boolean not null default false,
  done           boolean not null default false,
  clinic_id      uuid references public.clinics (id) on delete set null,
  created_by     uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

-- D7 Catatan kesehatan.
create table public.health_records (
  id          text primary key default gen_random_uuid()::text,
  patient_id  uuid not null references public.profiles (id) on delete cascade,
  type        public.record_type not null,
  recorded_at timestamptz not null,                  -- HealthRecord.time
  systolic    int check (systolic between 40 and 300),
  diastolic   int check (diastolic between 20 and 200),
  sugar       int check (sugar between 10 and 1000),
  note        text not null default '',
  created_at  timestamptz not null default now(),
  check (
    (type = 'tensi'     and systolic is not null and diastolic is not null) or
    (type = 'gulaDarah' and sugar is not null) or
    (type = 'keluhan')
  )
);

-- Indeks untuk pencarian per pasien (dashboard klinik membaca banyak pasien).
create index on public.family_links         (family_id);
create index on public.clinic_members       (user_id);
create index on public.clinic_patients      (patient_id);
create index on public.medication_schedules (patient_id);
create index on public.dose_logs            (patient_id, answered_at desc);
create index on public.control_visits       (patient_id, visit_at);
create index on public.control_visits       (clinic_id, visit_at);
create index on public.health_records       (patient_id, recorded_at desc);

-- updated_at otomatis.
create or replace function public.touch_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger touch_medication_schedules before update on public.medication_schedules
  for each row execute function public.touch_updated_at();
create trigger touch_control_visits before update on public.control_visits
  for each row execute function public.touch_updated_at();


-- ---------------------------------------------------------------------
-- 4. Fungsi bantu + Row Level Security
--
-- Fungsi bantu memakai SECURITY DEFINER supaya policy tidak saling
-- memanggil tanpa henti (infinite recursion) antar tabel.
-- ---------------------------------------------------------------------

-- Pengguna yang sedang masuk adalah keluarga yang sudah disetujui pasien ini.
create or replace function public.is_family_of(p_patient uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.family_links
    where patient_id = p_patient
      and family_id = (select auth.uid())
      and status = 'disetujui'
  );
$$;

-- Pengguna yang sedang masuk adalah petugas klinik ini.
create or replace function public.is_clinic_member(p_clinic uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.clinic_members
    where clinic_id = p_clinic and user_id = (select auth.uid())
  );
$$;

-- Pengguna yang sedang masuk adalah petugas klinik yang sudah disetujui pasien ini.
create or replace function public.is_clinic_of(p_patient uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.clinic_patients cp
    join public.clinic_members cm on cm.clinic_id = cp.clinic_id
    where cp.patient_id = p_patient
      and cp.status = 'disetujui'
      and cm.user_id = (select auth.uid())
  );
$$;

-- Boleh melihat data pasien: pasien itu sendiri, keluarganya, atau kliniknya.
create or replace function public.can_view_patient(p_patient uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_patient = (select auth.uid())
      or public.is_family_of(p_patient)
      or public.is_clinic_of(p_patient);
$$;

-- Ada tautan apa pun (termasuk yang masih menunggu) dengan pengguna lain.
-- Dipakai supaya nama orang di daftar permintaan tetap terlihat.
create or replace function public.is_linked_with(p_other uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
      select 1 from public.family_links
      where (patient_id = (select auth.uid()) and family_id = p_other)
         or (family_id = (select auth.uid()) and patient_id = p_other)
    )
    or exists (
      select 1
      from public.clinic_patients cp
      join public.clinic_members cm on cm.clinic_id = cp.clinic_id
      where cm.user_id = (select auth.uid()) and cp.patient_id = p_other
    );
$$;

alter table public.profiles             enable row level security;
alter table public.family_links         enable row level security;
alter table public.clinics              enable row level security;
alter table public.clinic_members       enable row level security;
alter table public.clinic_patients      enable row level security;
alter table public.medication_schedules enable row level security;
alter table public.medicine_stocks      enable row level security;
alter table public.dose_logs            enable row level security;
alter table public.control_visits       enable row level security;
alter table public.health_records       enable row level security;

-- profiles: lihat diri sendiri dan orang yang tertaut. Ubah hanya nama
-- sendiri (role dan kode undangan tidak bisa diubah langsung).
create policy "profil: lihat diri & yang tertaut" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or public.is_linked_with(id));
create policy "profil: ubah diri sendiri" on public.profiles
  for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
revoke update on public.profiles from anon, authenticated;
grant update (name) on public.profiles to authenticated;

-- family_links: kedua pihak bisa melihat dan memutus. Membuat & menyetujui
-- lewat RPC (bagian 5).
create policy "keluarga: lihat tautan sendiri" on public.family_links
  for select to authenticated
  using (patient_id = (select auth.uid()) or family_id = (select auth.uid()));
create policy "keluarga: putus tautan sendiri" on public.family_links
  for delete to authenticated
  using (patient_id = (select auth.uid()) or family_id = (select auth.uid()));

-- clinics: dilihat petugasnya, dan pasien yang punya tautan ke klinik itu.
create policy "klinik: lihat" on public.clinics
  for select to authenticated
  using (
    public.is_clinic_member(id)
    or exists (
      select 1 from public.clinic_patients cp
      where cp.clinic_id = clinics.id and cp.patient_id = (select auth.uid())
    )
  );

create policy "petugas: lihat rekan satu klinik" on public.clinic_members
  for select to authenticated
  using (public.is_clinic_member(clinic_id));

-- clinic_patients: pasien & petugas klinik bisa melihat dan memutus.
create policy "pasien klinik: lihat" on public.clinic_patients
  for select to authenticated
  using (patient_id = (select auth.uid()) or public.is_clinic_member(clinic_id));
create policy "pasien klinik: putus" on public.clinic_patients
  for delete to authenticated
  using (patient_id = (select auth.uid()) or public.is_clinic_member(clinic_id));

-- Data pasien (D2, D4, D5, D7): pasien baca-tulis, keluarga & klinik baca.
do $$
declare
  t text;
begin
  foreach t in array array['medication_schedules', 'medicine_stocks', 'dose_logs', 'health_records'] loop
    execute format(
      'create policy "lihat data pasien" on public.%I for select to authenticated
         using (public.can_view_patient(patient_id))', t);
    execute format(
      'create policy "pasien tambah" on public.%I for insert to authenticated
         with check (patient_id = (select auth.uid()))', t);
    execute format(
      'create policy "pasien ubah" on public.%I for update to authenticated
         using (patient_id = (select auth.uid()))
         with check (patient_id = (select auth.uid()))', t);
    execute format(
      'create policy "pasien hapus" on public.%I for delete to authenticated
         using (patient_id = (select auth.uid()))', t);
  end loop;
end $$;

-- D6 Jadwal kontrol: seperti di atas, ditambah klinik boleh menulis jadwal
-- kontrol milik kliniknya sendiri untuk pasien yang sudah menyetujui.
create policy "lihat data pasien" on public.control_visits
  for select to authenticated
  using (public.can_view_patient(patient_id));
create policy "pasien atau klinik tambah" on public.control_visits
  for insert to authenticated
  with check (
    (patient_id = (select auth.uid()) and clinic_id is null)
    or (clinic_id is not null and public.is_clinic_member(clinic_id) and public.is_clinic_of(patient_id))
  );
create policy "pasien atau klinik ubah" on public.control_visits
  for update to authenticated
  using (
    patient_id = (select auth.uid())
    or (clinic_id is not null and public.is_clinic_member(clinic_id) and public.is_clinic_of(patient_id))
  )
  with check (
    patient_id = (select auth.uid())
    or (clinic_id is not null and public.is_clinic_member(clinic_id) and public.is_clinic_of(patient_id))
  );
create policy "pasien atau klinik hapus" on public.control_visits
  for delete to authenticated
  using (
    patient_id = (select auth.uid())
    or (clinic_id is not null and public.is_clinic_member(clinic_id) and public.is_clinic_of(patient_id))
  );


-- ---------------------------------------------------------------------
-- 5. RPC (dipanggil dari Dart: supabase.rpc('nama', params: {...}))
--
-- Kesalahan dikirim sebagai exception berisi pesan bahasa Indonesia yang
-- siap ditampilkan (PostgrestException.message).
-- ---------------------------------------------------------------------

-- Kode 6 karakter tanpa O/I/0/1 agar tidak tertukar (sama dengan versi Dart).
create or replace function public.generate_invite_code()
returns text language plpgsql volatile set search_path = '' as $$
declare
  chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  code text;
begin
  loop
    code := '';
    for i in 1..6 loop
      code := code || substr(chars, 1 + floor(random() * length(chars))::int, 1);
    end loop;
    exit when not exists (select 1 from public.profiles where invite_code = code);
  end loop;
  return code;
end $$;

-- Keluarga memasukkan kode undangan pasien.
create or replace function public.request_family_link(p_code text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_me      uuid := auth.uid();
  v_patient public.profiles;
begin
  if (select role from public.profiles where id = v_me) is distinct from 'keluarga' then
    raise exception 'Hanya akun keluarga yang bisa menautkan pasien.';
  end if;

  select * into v_patient from public.profiles
  where role = 'pasien' and invite_code = upper(trim(p_code));
  if not found then
    raise exception 'Kode tidak ditemukan. Coba periksa lagi.';
  end if;

  if exists (select 1 from public.family_links
             where patient_id = v_patient.id and family_id = v_me) then
    raise exception 'Kamu sudah mengirim permintaan ke %.', v_patient.name;
  end if;

  insert into public.family_links (patient_id, family_id) values (v_patient.id, v_me);
end $$;

-- Pasien menyetujui permintaan keluarga.
create or replace function public.approve_family_link(p_family uuid)
returns void language sql security definer set search_path = '' as $$
  update public.family_links set status = 'disetujui'
  where patient_id = (select auth.uid()) and family_id = p_family;
$$;

-- Petugas klinik memasukkan kode undangan pasien.
create or replace function public.request_clinic_link(p_clinic uuid, p_code text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_patient public.profiles;
begin
  if not public.is_clinic_member(p_clinic) then
    raise exception 'Kamu bukan petugas klinik ini.';
  end if;

  select * into v_patient from public.profiles
  where role = 'pasien' and invite_code = upper(trim(p_code));
  if not found then
    raise exception 'Kode tidak ditemukan. Coba periksa lagi.';
  end if;

  if exists (select 1 from public.clinic_patients
             where clinic_id = p_clinic and patient_id = v_patient.id) then
    raise exception '% sudah terdaftar atau masih menunggu persetujuan.', v_patient.name;
  end if;

  insert into public.clinic_patients (clinic_id, patient_id, requested_by)
  values (p_clinic, v_patient.id, auth.uid());
end $$;

-- Pasien menyetujui klinik.
create or replace function public.approve_clinic_link(p_clinic uuid)
returns void language sql security definer set search_path = '' as $$
  update public.clinic_patients set status = 'disetujui', approved_at = now()
  where clinic_id = p_clinic and patient_id = (select auth.uid());
$$;

-- Pasien membuat kode undangan baru. Kode lama tidak berlaku lagi.
create or replace function public.renew_invite_code()
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_code text := public.generate_invite_code();
begin
  update public.profiles set invite_code = v_code
  where id = auth.uid() and role = 'pasien';
  if not found then
    raise exception 'Hanya akun pasien yang punya kode undangan.';
  end if;
  return v_code;
end $$;

revoke execute on function public.request_family_link(text)       from public, anon;
revoke execute on function public.approve_family_link(uuid)       from public, anon;
revoke execute on function public.request_clinic_link(uuid, text) from public, anon;
revoke execute on function public.approve_clinic_link(uuid)       from public, anon;
revoke execute on function public.renew_invite_code()             from public, anon;
revoke execute on function public.generate_invite_code()          from public, anon, authenticated;
grant  execute on function public.request_family_link(text)       to authenticated;
grant  execute on function public.approve_family_link(uuid)       to authenticated;
grant  execute on function public.request_clinic_link(uuid, text) to authenticated;
grant  execute on function public.approve_clinic_link(uuid)       to authenticated;
grant  execute on function public.renew_invite_code()             to authenticated;


-- ---------------------------------------------------------------------
-- 6. Profil otomatis saat daftar
--
-- Dart: supabase.auth.signUp(email: ..., password: ...,
--         data: {'name': 'Ibu Siti', 'role': 'pasien'})
-- Role dari aplikasi hanya boleh 'pasien' atau 'keluarga'. Akun klinik
-- dibuat admin (lihat contoh di bawah), bukan lewat daftar sendiri.
-- ---------------------------------------------------------------------

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_role public.user_role :=
    case new.raw_user_meta_data ->> 'role'
      when 'keluarga' then 'keluarga'::public.user_role
      else 'pasien'::public.user_role
    end;
begin
  insert into public.profiles (id, name, email, role, invite_code)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'name'), ''), split_part(new.email, '@', 1)),
    new.email,
    v_role,
    case when v_role = 'pasien' then public.generate_invite_code() end
  );
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- ---------------------------------------------------------------------
-- 7. Realtime: dashboard keluarga & klinik ikut berubah saat pasien
-- mencatat. Realtime tetap mengikuti RLS di atas.
-- ---------------------------------------------------------------------

alter publication supabase_realtime add table
  public.dose_logs, public.medicine_stocks, public.health_records, public.control_visits;


-- ---------------------------------------------------------------------
-- Contoh membuat akun klinik (jalankan manual, BUKAN bagian migrasi):
--
-- 1) Authentication → Users → Add user: klinik@demo.com
-- 2) Lalu jalankan:
--
--   with c as (
--     insert into public.clinics (name, address)
--     values ('Klinik Sehat Bersama', 'Jl. Contoh No. 1') returning id
--   )
--   insert into public.clinic_members (clinic_id, user_id)
--   select c.id, p.id from c, public.profiles p where p.email = 'klinik@demo.com';
--
--   update public.profiles set role = 'klinik', invite_code = null
--   where email = 'klinik@demo.com';
-- ---------------------------------------------------------------------
