-- D4: jawaban pasien ("sudah" atau "dilewati") tidak boleh tertimpa status
-- "terlewat" yang dikirim belakangan, misalnya dari HP yang lama offline
-- atau dari HP kedua yang belum tahu pasien sudah menjawab.
create or replace function public.keep_patient_answer()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status = 'terlewat' and old.status in ('sudah', 'dilewati') then
    return old;
  end if;
  return new;
end $$;

create trigger dose_logs_keep_answer
  before update on public.dose_logs
  for each row execute function public.keep_patient_answer();
