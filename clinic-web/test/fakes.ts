import { AuthApiError } from "@supabase/supabase-js";
import type { AccountRemote, OverviewRemote, PatientLinkRemote } from "@/lib/clinic/remote";
import type {
  AppUser,
  Clinic,
  ClinicPatient,
  ControlVisit,
  DoseLog,
  HealthRecord,
  MedicationSchedule,
} from "@/lib/clinic/types";

/** Supabase palsu untuk login: akun disimpan di memori. */
export class FakeAccountRemote implements AccountRemote {
  private readonly accounts = new Map<string, { password: string; user: AppUser; clinic: Clinic | null }>();
  currentUserId: string | null = null;
  offline = false;
  failProfile = false;
  signInCalls = 0;
  signOutCalls = 0;

  add(user: AppUser, clinic: Clinic | null = null, password = "rahasia") {
    this.accounts.set(user.email, { password, user, clinic });
    return this;
  }

  async signIn(email: string, password: string) {
    this.signInCalls++;
    if (this.offline) throw new TypeError("fetch failed");
    const account = this.accounts.get(email);
    if (!account || account.password !== password) {
      throw new AuthApiError("Invalid login credentials", 400, "invalid_credentials");
    }
    this.currentUserId = account.user.id;
    return account.user.id;
  }

  async signOut() {
    this.signOutCalls++;
    this.currentUserId = null;
  }

  async fetchProfile(userId: string) {
    return this.find(userId).user;
  }

  async fetchClinicOf(userId: string) {
    return this.find(userId).clinic;
  }

  private find(userId: string) {
    if (this.offline || this.failProfile) throw new TypeError("fetch failed");
    const account = [...this.accounts.values()].find((a) => a.user.id === userId);
    if (!account) throw new Error("profil tidak ada");
    return account;
  }
}

/** Data beranda palsu. Rentang tanggal disaring seperti query aslinya. */
export class FakeOverviewRemote implements OverviewRemote {
  patients: ClinicPatient[] = [];
  visits: ControlVisit[] = [];
  records: HealthRecord[] = [];
  schedules: MedicationSchedule[] = [];
  doseLogs: DoseLog[] = [];
  offline = false;
  loads = 0;
  watching = false;
  notify: () => void = () => {};

  async fetchPatients() {
    this.loads++;
    this.check();
    return [...this.patients];
  }

  async fetchVisits(from: Date, to: Date) {
    this.check();
    return this.visits.filter((v) => v.date >= from && v.date < to);
  }

  async fetchRecords(since: Date) {
    this.check();
    return this.records.filter((r) => r.time >= since);
  }

  async fetchSchedules(activeSince: Date) {
    this.check();
    return this.schedules.filter((s) => s.endDate >= activeSince);
  }

  async fetchDoseLogs(since: Date) {
    this.check();
    return this.doseLogs.filter((log) => log.answeredAt >= since);
  }

  watch(_clinicId: string, onChange: () => void) {
    this.watching = true;
    this.notify = onChange;
    return () => {
      this.watching = false;
    };
  }

  private check() {
    if (this.offline) throw new TypeError("fetch failed");
  }
}

/**
 * Tautan klinik–pasien palsu. Meniru RPC `request_clinic_link`: kode harus
 * milik pasien, dan pasien yang sama tidak boleh diminta dua kali.
 */
export class FakePatientLinkRemote implements PatientLinkRemote {
  /** Kode undangan → pasien. */
  codes = new Map<string, { id: string; name: string }>();
  /** `<klinik>|<pasien>` → status. */
  links = new Map<string, "menunggu" | "disetujui">();
  offline = false;
  calls: string[] = [];

  async requestLink(clinicId: string, code: string) {
    this.calls.push(`minta ${code}`);
    if (this.offline) throw { message: "TypeError: fetch failed", details: "", hint: "", code: "" };
    const patient = this.codes.get(code.trim().toUpperCase());
    if (!patient) throw { message: "Kode tidak ditemukan. Coba periksa lagi.", code: "P0001" };
    const key = `${clinicId}|${patient.id}`;
    if (this.links.has(key)) {
      throw { message: `${patient.name} sudah terdaftar atau masih menunggu persetujuan.`, code: "P0001" };
    }
    this.links.set(key, "menunggu");
  }

  async unlink(clinicId: string, patientId: string) {
    this.calls.push(`lepas ${patientId}`);
    if (this.offline) throw new Error("Waktu tunggu habis");
    this.links.delete(`${clinicId}|${patientId}`);
  }
}
