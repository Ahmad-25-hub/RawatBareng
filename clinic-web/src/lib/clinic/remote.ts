import type { SupabaseClient } from "@supabase/supabase-js";
import {
  clinicFromRow,
  doseLogFromRow,
  patientFromRows,
  recordFromRow,
  scheduleFromRow,
  userFromRow,
  visitFromRow,
  type AppUser,
  type Clinic,
  type ClinicPatient,
  type ControlVisit,
  type DoseLog,
  type HealthRecord,
  type MedicationSchedule,
} from "./types";

/**
 * Akun dan klinik petugas. Dipakai saat masuk (Server Action) dan saat
 * membuka dashboard (Server Component). Unit test memakai versi palsu.
 */
export interface AccountRemote {
  /** Masuk lalu mengembalikan ID akun. Melempar AuthError jika ditolak. */
  signIn(email: string, password: string): Promise<string>;
  signOut(): Promise<void>;
  fetchProfile(userId: string): Promise<AppUser>;
  /** Klinik tempat akun ini bertugas, atau null jika belum didaftarkan admin. */
  fetchClinicOf(userId: string): Promise<Clinic | null>;
}

/**
 * Data beranda. Batasnya diatur RLS di database: akun klinik hanya menerima
 * data pasien yang sudah menyetujui kliniknya.
 */
export interface OverviewRemote {
  /** Pasien klinik, yang sudah disetujui maupun yang masih menunggu. */
  fetchPatients(clinicId: string): Promise<ClinicPatient[]>;
  /** Jadwal kontrol pasien klinik dari [from] sampai sebelum [to]. */
  fetchVisits(from: Date, to: Date): Promise<ControlVisit[]>;
  /** Catatan kesehatan pasien klinik sejak [since], terbaru lebih dulu. */
  fetchRecords(since: Date): Promise<HealthRecord[]>;
  /** Jadwal obat pasien klinik yang tanggal selesainya tidak sebelum [activeSince]. */
  fetchSchedules(activeSince: Date): Promise<MedicationSchedule[]>;
  /** Jawaban minum obat pasien klinik sejak [since]. */
  fetchDoseLogs(since: Date): Promise<DoseLog[]>;
  /**
   * Memanggil [onChange] setiap ada perubahan yang tampil di dashboard
   * (Supabase Realtime). Mengembalikan fungsi untuk berhenti mendengarkan.
   */
  watch(clinicId: string, onChange: () => void): () => void;
}

/**
 * Menautkan dan melepas pasien (fitur K6). Persetujuan tetap di tangan
 * pasien, lewat aplikasinya.
 */
export interface PatientLinkRemote {
  /**
   * Meminta tautan dengan kode undangan pasien (RPC `request_clinic_link`).
   * Melempar kesalahan berpesan bahasa Indonesia jika kode salah atau pasien
   * sudah terdaftar.
   */
  requestLink(clinicId: string, code: string): Promise<void>;
  /** Menghapus tautan, baik yang masih menunggu maupun yang sudah disetujui. */
  unlink(clinicId: string, patientId: string): Promise<void>;
}

const TIMEOUT_MS = 10_000;

/** Batas baris per permintaan di Supabase (max rows bawaan). */
const PAGE_SIZE = 1000;

/** Menyerah setelah 10 detik, sama dengan aplikasi HP. */
export function withTimeout<T>(work: PromiseLike<T>): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error("Waktu tunggu habis")), TIMEOUT_MS);
    Promise.resolve(work).then(
      (value) => {
        clearTimeout(timer);
        resolve(value);
      },
      (error: unknown) => {
        clearTimeout(timer);
        reject(error);
      },
    );
  });
}

/** Hasil query Supabase: kesalahan dilempar supaya penanganannya satu jalur. */
export async function rows<T>(query: PromiseLike<{ data: T | null; error: unknown }>): Promise<T> {
  const { data, error } = await withTimeout(query);
  if (error) throw error;
  return data as T;
}

type Row = Record<string, unknown>;

/** Mengambil semua halaman hasil query, 1000 baris setiap kali. */
async function allRows(page: (from: number, to: number) => PromiseLike<{ data: Row[] | null; error: unknown }>) {
  const result: Row[] = [];
  for (let from = 0; ; from += PAGE_SIZE) {
    const data = await rows<Row[]>(page(from, from + PAGE_SIZE - 1));
    result.push(...data);
    if (data.length < PAGE_SIZE) return result;
  }
}

/** "2026-12-09" untuk kolom bertipe date. */
function dateText(date: Date): string {
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export function createAccountRemote(db: SupabaseClient): AccountRemote {
  return {
    async signIn(email, password) {
      const { data, error } = await withTimeout(db.auth.signInWithPassword({ email, password }));
      if (error) throw error;
      return data.user.id;
    },

    async signOut() {
      const { error } = await db.auth.signOut();
      if (error) throw error;
    },

    async fetchProfile(userId) {
      const row = await rows<Row>(db.from("profiles").select("id, name, email, role").eq("id", userId).single());
      return userFromRow(row);
    },

    async fetchClinicOf(userId) {
      const data = await rows<Row[]>(
        db
          .from("clinic_members")
          .select("created_at, clinics(id, name, address)")
          .eq("user_id", userId)
          .order("created_at")
          .limit(1),
      );
      const clinic = data[0]?.clinics as Row | null | undefined;
      return clinic ? clinicFromRow(clinic) : null;
    },
  };
}

/**
 * [getDb] baru dipanggil saat data diminta, jadi aman dibuat saat halaman
 * dirender di server; query-nya sendiri hanya berjalan di browser.
 */
export function createOverviewRemote(getDb: () => SupabaseClient): OverviewRemote {
  return {
    async fetchPatients(clinicId) {
      const db = getDb();
      const links = await rows<Row[]>(
        db.from("clinic_patients").select("patient_id, status, created_at, approved_at").eq("clinic_id", clinicId),
      );
      if (links.length === 0) return [];

      // Nama pasien boleh dibaca klinik yang tertaut (RLS `is_linked_with`),
      // termasuk yang masih menunggu persetujuan.
      const ids = links.map((link) => link.patient_id as string);
      const profiles = await rows<Row[]>(db.from("profiles").select("id, name, email").in("id", ids));
      const byId = new Map(profiles.map((row) => [row.id as string, row]));
      return links.map((link) => patientFromRows(link, byId.get(link.patient_id as string)));
    },

    async fetchVisits(from, to) {
      const data = await rows<Row[]>(
        getDb()
          .from("control_visits")
          .select("*, clinics(name)")
          .gte("visit_at", from.toISOString())
          .lt("visit_at", to.toISOString())
          .order("visit_at"),
      );
      return data.map(visitFromRow);
    },

    async fetchRecords(since) {
      const data = await rows<Row[]>(
        getDb()
          .from("health_records")
          .select("*")
          .gte("recorded_at", since.toISOString())
          .order("recorded_at", { ascending: false })
          .limit(500),
      );
      return data.map(recordFromRow);
    },

    async fetchSchedules(activeSince) {
      const data = await rows<Row[]>(
        getDb().from("medication_schedules").select("*").gte("end_date", dateText(activeSince)).order("start_date"),
      );
      return data.map(scheduleFromRow);
    },

    async fetchDoseLogs(since) {
      const data = await allRows((from, to) =>
        getDb()
          .from("dose_logs")
          .select("patient_id, dose_key, status, answered_at")
          .gte("answered_at", since.toISOString())
          .order("answered_at")
          .order("dose_key")
          .range(from, to),
      );
      return data.map(doseLogFromRow);
    },

    watch(clinicId, onChange) {
      const db = getDb();
      const channel = db
        .channel(`dashboard-klinik-${Date.now()}`)
        .on(
          "postgres_changes",
          { event: "*", schema: "public", table: "clinic_patients", filter: `clinic_id=eq.${clinicId}` },
          onChange,
        )
        .on("postgres_changes", { event: "*", schema: "public", table: "control_visits" }, onChange)
        .on("postgres_changes", { event: "*", schema: "public", table: "health_records" }, onChange)
        .on("postgres_changes", { event: "*", schema: "public", table: "dose_logs" }, onChange)
        .on("postgres_changes", { event: "*", schema: "public", table: "medication_schedules" }, onChange)
        .subscribe();
      return () => {
        void db.removeChannel(channel);
      };
    },
  };
}

/** Sama seperti [createOverviewRemote]: query hanya berjalan di browser. */
export function createPatientLinkRemote(getDb: () => SupabaseClient): PatientLinkRemote {
  return {
    async requestLink(clinicId, code) {
      await rows(getDb().rpc("request_clinic_link", { p_clinic: clinicId, p_code: code }));
    },

    async unlink(clinicId, patientId) {
      await rows(getDb().from("clinic_patients").delete().eq("clinic_id", clinicId).eq("patient_id", patientId));
    },
  };
}
