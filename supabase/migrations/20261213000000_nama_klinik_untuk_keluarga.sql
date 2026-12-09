-- D6: keluarga ikut melihat nama klinik yang membuat jadwal kontrol pasien
-- yang mereka pantau ("Dijadwalkan oleh Klinik Sehat Bersama").
-- Hanya klinik yang sudah disetujui pasien itu, dan hanya untuk keluarga
-- yang juga sudah disetujui.

-- SECURITY DEFINER karena keluarga tidak boleh membaca clinic_patients
-- secara langsung.
create or replace function public.is_clinic_of_my_patient(p_clinic uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.clinic_patients cp
    join public.family_links fl on fl.patient_id = cp.patient_id
    where cp.clinic_id = p_clinic
      and cp.status = 'disetujui'
      and fl.family_id = (select auth.uid())
      and fl.status = 'disetujui'
  );
$$;

create policy "klinik: dilihat keluarga pasiennya" on public.clinics
  for select to authenticated
  using (public.is_clinic_of_my_patient(id));
