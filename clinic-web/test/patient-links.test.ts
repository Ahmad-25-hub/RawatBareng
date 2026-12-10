import { describe, expect, it } from "vitest";
import { offlineMessage } from "@/lib/auth/messages";
import {
  emptyCodeMessage,
  invalidCodeMessage,
  linkErrorMessage,
  normalizeInviteCode,
  requestPatientLink,
  unlinkPatient,
} from "@/lib/clinic/patient-links";
import { FakePatientLinkRemote } from "./fakes";

function remote() {
  const fake = new FakePatientLinkRemote();
  fake.codes.set("DEWI24", { id: "dewi", name: "Ibu Dewi Lestari" });
  fake.codes.set("SITI24", { id: "siti", name: "Ibu Siti Aminah" });
  fake.links.set("c1|siti", "disetujui");
  return fake;
}

describe("tambah dan lepas pasien (K6)", () => {
  it("kode undangan dirapikan dan diperiksa sebelum dikirim", async () => {
    expect(normalizeInviteCode(" dewi-24 ")).toBe("DEWI24");
    expect(normalizeInviteCode("de wi 24")).toBe("DEWI24");

    const fake = remote();
    expect(await requestPatientLink(fake, "c1", "  ")).toEqual({ ok: false, message: emptyCodeMessage });
    expect(await requestPatientLink(fake, "c1", "DEWI2")).toEqual({ ok: false, message: invalidCodeMessage });
    expect(await requestPatientLink(fake, "c1", "DEWI24!")).toEqual({ ok: false, message: invalidCodeMessage });
    expect(fake.calls, "isian salah tidak dikirim ke server").toEqual([]);
  });

  it("kode benar: tautan menunggu persetujuan pasien", async () => {
    const fake = remote();
    expect(await requestPatientLink(fake, "c1", "dewi24")).toEqual({ ok: true });
    expect(fake.calls).toEqual(["minta DEWI24"]);
    expect(fake.links.get("c1|dewi")).toBe("menunggu");
  });

  it("pesan dari database diteruskan apa adanya", async () => {
    const fake = remote();
    expect(await requestPatientLink(fake, "c1", "ABCDEF")).toEqual({
      ok: false,
      message: "Kode tidak ditemukan. Coba periksa lagi.",
    });
    expect(await requestPatientLink(fake, "c1", "SITI24")).toEqual({
      ok: false,
      message: "Ibu Siti Aminah sudah terdaftar atau masih menunggu persetujuan.",
    });
  });

  it("tanpa internet: pesan jelas", async () => {
    const fake = remote();
    fake.offline = true;
    expect(await requestPatientLink(fake, "c1", "DEWI24")).toEqual({ ok: false, message: offlineMessage });
    expect(await unlinkPatient(fake, "c1", "siti")).toEqual({ ok: false, message: offlineMessage });
    expect(fake.links.get("c1|siti"), "tautan tetap ada").toBe("disetujui");
  });

  it("lepas tautan dan batalkan permintaan", async () => {
    const fake = remote();
    await requestPatientLink(fake, "c1", "DEWI24");
    expect(await unlinkPatient(fake, "c1", "dewi")).toEqual({ ok: true });
    expect(await unlinkPatient(fake, "c1", "siti")).toEqual({ ok: true });
    expect(fake.links.size).toBe(0);
  });

  it("kesalahan database lain ditampilkan dengan awalan Gagal", () => {
    expect(linkErrorMessage({ code: "42501", message: "permission denied" })).toBe("Gagal: permission denied");
    expect(linkErrorMessage(new TypeError("fetch failed"))).toBe(offlineMessage);
  });
});
