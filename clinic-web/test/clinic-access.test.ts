import { AuthRetryableFetchError } from "@supabase/supabase-js";
import { beforeEach, describe, expect, it } from "vitest";
import { openClinicAccount, signInClinic } from "@/lib/auth/clinic-access";
import {
  authMessage,
  emptyMessage,
  invalidEmailMessage,
  loadMessage,
  noClinicMessage,
  notClinicMessage,
  offlineMessage,
  rejectMessage,
} from "@/lib/auth/messages";
import type { Clinic } from "@/lib/clinic/types";
import { FakeAccountRemote } from "./fakes";

const clinic: Clinic = { id: "c1", name: "Klinik Sehat Bersama", address: "Jl. Contoh No. 1" };

let remote: FakeAccountRemote;

beforeEach(() => {
  remote = new FakeAccountRemote()
    .add({ id: "k", name: "Petugas Klinik", email: "klinik@demo.com", role: "klinik" }, clinic)
    .add({ id: "p", name: "Ibu Siti Aminah", email: "pasien@demo.com", role: "pasien" })
    .add({ id: "f", name: "Rina Wulandari", email: "keluarga@demo.com", role: "keluarga" })
    .add({ id: "x", name: "Petugas Baru", email: "baru@demo.com", role: "klinik" });
});

describe("masuk ke dashboard (K1)", () => {
  it("petugas klinik bisa masuk dan kliniknya ikut dimuat", async () => {
    const result = await signInClinic(remote, "  Klinik@Demo.com ", "rahasia");
    expect(result.ok).toBe(true);
    if (!result.ok) return;
    expect(result.user.name).toBe("Petugas Klinik");
    expect(result.clinic.name).toBe("Klinik Sehat Bersama");
    expect(remote.currentUserId).toBe("k");
  });

  it("akun pasien dan keluarga ditolak lalu langsung dikeluarkan", async () => {
    for (const email of ["pasien@demo.com", "keluarga@demo.com"]) {
      expect(await signInClinic(remote, email, "rahasia")).toEqual({ ok: false, message: notClinicMessage });
      expect(remote.currentUserId, `sesi ${email} harus diakhiri`).toBeNull();
    }
    expect(remote.signOutCalls).toBe(2);
  });

  it("akun klinik yang belum didaftarkan ke klinik ditolak", async () => {
    expect(await signInClinic(remote, "baru@demo.com", "rahasia")).toEqual({ ok: false, message: noClinicMessage });
    expect(remote.currentUserId).toBeNull();
  });

  it("kolom kosong, email salah format, dan kata sandi salah", async () => {
    expect(await signInClinic(remote, "", "")).toEqual({ ok: false, message: emptyMessage });
    expect(await signInClinic(remote, "klinik", "rahasia")).toEqual({ ok: false, message: invalidEmailMessage });
    expect(remote.signInCalls, "tidak perlu bertanya ke server").toBe(0);

    expect(await signInClinic(remote, "klinik@demo.com", "salah")).toEqual({
      ok: false,
      message: "Email atau kata sandi salah",
    });
    expect(remote.currentUserId).toBeNull();
  });

  it("tanpa internet: pesan jelas dan tetap di layar masuk", async () => {
    remote.offline = true;
    expect(await signInClinic(remote, "klinik@demo.com", "rahasia")).toEqual({ ok: false, message: offlineMessage });
    expect(authMessage(new AuthRetryableFetchError("fetch failed", 0))).toBe(offlineMessage);
  });

  it("profil gagal dimuat setelah masuk: sesi tidak dibiarkan menggantung", async () => {
    remote.failProfile = true;
    expect(await signInClinic(remote, "klinik@demo.com", "rahasia")).toEqual({ ok: false, message: loadMessage });
    expect(remote.currentUserId).toBeNull();
  });
});

describe("membuka dashboard dengan sesi tersimpan", () => {
  it("hanya akun klinik yang diterima", async () => {
    const klinik = await openClinicAccount(remote, "k");
    expect(klinik.ok && klinik.clinic.id).toBe("c1");

    expect(await openClinicAccount(remote, "f")).toEqual({
      ok: false,
      reason: "bukan-klinik",
      message: notClinicMessage,
    });
    expect(await openClinicAccount(remote, "x")).toMatchObject({ ok: false, reason: "tanpa-klinik" });
    // Yang mengeluarkan akun adalah /keluar, bukan pemeriksaan ini.
    expect(remote.signOutCalls).toBe(0);
  });

  it("gagal memuat profil: sesi tidak dihapus, cukup dicoba lagi", async () => {
    remote.failProfile = true;
    expect(await openClinicAccount(remote, "k")).toEqual({ ok: false, reason: "gagal-memuat", message: loadMessage });
    expect(remote.signOutCalls).toBe(0);
  });

  it("alasan penolakan di alamat /masuk diterjemahkan ke pesan", () => {
    expect(rejectMessage("bukan-klinik")).toBe(notClinicMessage);
    expect(rejectMessage("tanpa-klinik")).toBe(noClinicMessage);
    expect(rejectMessage("<script>")).toBeNull();
    expect(rejectMessage(null)).toBeNull();
  });
});
