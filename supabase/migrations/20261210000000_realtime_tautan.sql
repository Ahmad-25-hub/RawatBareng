-- Permintaan keluarga/klinik, persetujuan, dan pencabutan langsung terlihat
-- di aplikasi tanpa membuka ulang (AccountService mendengarkan tabel ini).
-- Realtime tetap mengikuti RLS: tiap orang hanya menerima tautannya sendiri.
alter publication supabase_realtime add table public.family_links, public.clinic_patients;
