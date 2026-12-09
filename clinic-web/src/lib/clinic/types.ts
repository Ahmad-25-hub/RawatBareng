// Bentuk data dashboard klinik. Nama kolom dan nilai enum sama dengan skema
// Supabase (supabase/migrations) dan model di aplikasi HP (lib/models).

/** Peran akun, sama dengan enum `user_role`. */
export type Role = "pasien" | "keluarga" | "klinik";

/** Satu baris `profiles`. */
export interface AppUser {
  id: string;
  name: string;
  email: string;
  role: Role;
}

/** Rumah sakit atau klinik (tabel `clinics`). */
export interface Clinic {
  id: string;
  name: string;
  address: string;
}

/** Status tautan, sama dengan enum `link_status`. */
export type LinkStatus = "menunggu" | "disetujui";

/**
 * Pasien yang tertaut ke klinik: satu baris `clinic_patients` ditambah nama
 * dan email dari `profiles`. Statusnya menunggu sampai pasien menyetujui dari
 * aplikasinya.
 */
export interface ClinicPatient {
  id: string;
  name: string;
  email: string;
  status: LinkStatus;
  requestedAt: Date;
  approvedAt: Date | null;
}

/** Satu jadwal kontrol (tabel `control_visits`). */
export interface ControlVisit {
  id: string;
  patientId: string;
  date: Date;
  place: string;
  doctor: string;
  note: string;
  referralReady: boolean;
  done: boolean;
  /** Terisi jika jadwal dibuat klinik lewat dashboard. */
  clinicId: string | null;
  clinicName: string | null;
}

/** Jenis catatan, sama dengan enum `record_type`. */
export type RecordType = "tensi" | "gulaDarah" | "keluhan";

/** Penilaian sederhana sebuah angka. Hanya panduan umum, bukan diagnosis. */
export type RecordLevel = "rendah" | "normal" | "tinggi";

/** Satu catatan kesehatan (tabel `health_records`). */
export interface HealthRecord {
  id: string;
  patientId: string;
  type: RecordType;
  time: Date;
  systolic: number | null;
  diastolic: number | null;
  sugar: number | null;
  note: string;
}

export const isApproved = (patient: ClinicPatient) => patient.status === "disetujui";

// ---------------------------------------------------------------------------
// Penilaian angka: batasnya sama dengan aplikasi HP (HealthRecord.level),
// jadi pasien, keluarga, dan klinik melihat penilaian yang sama.
// ---------------------------------------------------------------------------

/** Batas umum: tinggi mulai 140/90, rendah di bawah 90/60. */
export function bloodPressureLevel(systolic: number, diastolic: number): RecordLevel {
  if (systolic >= 140 || diastolic >= 90) return "tinggi";
  if (systolic < 90 || diastolic < 60) return "rendah";
  return "normal";
}

/** null berarti tidak dinilai (keluhan, atau gula darah di rentang tengah). */
export function recordLevel(record: HealthRecord): RecordLevel | null {
  switch (record.type) {
    case "tensi":
      if (record.systolic == null || record.diastolic == null) return null;
      return bloodPressureLevel(record.systolic, record.diastolic);
    case "gulaDarah":
      if (record.sugar == null) return null;
      if (record.sugar < 70) return "rendah";
      if (record.sugar >= 200) return "tinggi";
      return null;
    case "keluhan":
      return null;
  }
}

/** "140/90", "120", atau isi keluhan. */
export function recordValue(record: HealthRecord): string {
  switch (record.type) {
    case "tensi":
      return `${record.systolic}/${record.diastolic}`;
    case "gulaDarah":
      return `${record.sugar}`;
    case "keluhan":
      return record.note;
  }
}

export function recordUnit(type: RecordType): string {
  return type === "tensi" ? "mmHg" : type === "gulaDarah" ? "mg/dL" : "";
}

// ---------------------------------------------------------------------------
// Dari baris Supabase
// ---------------------------------------------------------------------------

type Row = Record<string, unknown>;

const text = (value: unknown, fallback = "") => (typeof value === "string" ? value : fallback);
const numberOrNull = (value: unknown) => (typeof value === "number" ? value : null);

export function userFromRow(row: Row): AppUser {
  return {
    id: text(row.id),
    name: text(row.name),
    email: text(row.email),
    role: text(row.role) as Role,
  };
}

export function clinicFromRow(row: Row): Clinic {
  return { id: text(row.id), name: text(row.name), address: text(row.address) };
}

export function patientFromRows(link: Row, profile: Row | undefined): ClinicPatient {
  const approvedAt = text(link.approved_at);
  return {
    id: text(link.patient_id),
    name: text(profile?.name, "Pasien"),
    email: text(profile?.email),
    status: text(link.status) as LinkStatus,
    requestedAt: new Date(text(link.created_at)),
    approvedAt: approvedAt ? new Date(approvedAt) : null,
  };
}

/** Dari satu baris `control_visits`, diambil bersama `clinics(name)`. */
export function visitFromRow(row: Row): ControlVisit {
  const clinic = row.clinics as Row | null | undefined;
  return {
    id: text(row.id),
    patientId: text(row.patient_id),
    date: new Date(text(row.visit_at)),
    place: text(row.place),
    doctor: text(row.doctor),
    note: text(row.note),
    referralReady: row.referral_ready === true,
    done: row.done === true,
    clinicId: typeof row.clinic_id === "string" ? row.clinic_id : null,
    clinicName: typeof clinic?.name === "string" ? clinic.name : null,
  };
}

export function recordFromRow(row: Row): HealthRecord {
  return {
    id: text(row.id),
    patientId: text(row.patient_id),
    type: text(row.type) as RecordType,
    time: new Date(text(row.recorded_at)),
    systolic: numberOrNull(row.systolic),
    diastolic: numberOrNull(row.diastolic),
    sugar: numberOrNull(row.sugar),
    note: text(row.note),
  };
}
