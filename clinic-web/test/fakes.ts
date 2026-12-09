import { AuthApiError } from "@supabase/supabase-js";
import type { AccountRemote, OverviewRemote } from "@/lib/clinic/remote";
import type { AppUser, Clinic, ClinicPatient, ControlVisit, HealthRecord } from "@/lib/clinic/types";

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
