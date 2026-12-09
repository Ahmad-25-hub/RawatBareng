-- D2: jadwal obat yang diubah pasien langsung terlihat di HP keluarga dan
-- dashboard klinik. Realtime tetap mengikuti RLS.
alter publication supabase_realtime add table public.medication_schedules;
