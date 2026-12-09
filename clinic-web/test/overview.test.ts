import { afterEach, describe, expect, it, vi } from "vitest";
import { summarize } from "@/lib/clinic/overview";
import { loadError, OverviewStore } from "@/lib/clinic/overview-store";
import type { ClinicPatient, ControlVisit, HealthRecord } from "@/lib/clinic/types";
import { FakeOverviewRemote } from "./fakes";

// Rabu, 9 Desember 2026 pukul 10.00. Pekan ini: Senin 7 – Minggu 13 Desember.
const now = new Date(2026, 11, 9, 10);
const at = (day: number, hour: number) => new Date(2026, 11, day, hour);

function patient(id: string, name: string, approved = true): ClinicPatient {
  return {
    id,
    name,
    email: `${id}@demo.com`,
    status: approved ? "disetujui" : "menunggu",
    requestedAt: at(6, 10),
    approvedAt: approved ? at(6, 12) : null,
  };
}

function visit(id: string, patientId: string, date: Date, done = false): ControlVisit {
  return {
    id,
    patientId,
    date,
    place: "RSUD Kota",
    doctor: "",
    note: "",
    referralReady: false,
    done,
    clinicId: null,
    clinicName: null,
  };
}

function record(id: string, patientId: string, time: Date, values: Partial<HealthRecord>): HealthRecord {
  return {
    id,
    patientId,
    type: "tensi",
    time,
    systolic: null,
    diastolic: null,
    sugar: null,
    note: "",
    ...values,
  };
}

function demoRemote() {
  const remote = new FakeOverviewRemote();
  remote.patients = [
    patient("dewi", "Dewi Lestari", false),
    patient("siti", "Ibu Siti Aminah"),
    patient("budi", "Pak Budi Santoso"),
  ];
  remote.visits = [
    visit("v1", "siti", at(7, 9), true), // Senin, sudah kontrol
    visit("v2", "budi", at(9, 13)), // hari ini
    visit("v3", "siti", at(14, 8)), // Senin depan
    visit("v4", "dewi", at(10, 8)), // belum menyetujui klinik
  ];
  remote.records = [
    record("r1", "siti", at(9, 7), { systolic: 150, diastolic: 95 }), // tinggi
    record("r2", "siti", at(8, 7), { systolic: 120, diastolic: 80 }),
    record("r3", "budi", at(7, 6), { type: "gulaDarah", sugar: 65 }), // rendah
    record("r4", "budi", at(1, 9), { type: "keluhan", note: "Pusing" }), // lebih dari 7 hari lalu
    record("r5", "dewi", at(9, 8), { systolic: 160, diastolic: 100 }), // belum menyetujui
  ];
  return remote;
}

afterEach(() => {
  vi.useRealTimers();
});

describe("beranda dashboard klinik", () => {
  it("ringkasan hanya menghitung pasien yang sudah menyetujui", async () => {
    const store = new OverviewStore("c1", demoRemote(), () => now);
    await store.start();
    const state = store.getSnapshot();
    const summary = summarize(state.data, now);

    expect(state.updatedAt).toEqual(now);
    expect(state.data.patients.map((p) => p.id)).toEqual(["siti", "budi", "dewi"]);
    expect(summary.approvedPatients).toHaveLength(2);
    expect(summary.pendingPatients.map((p) => p.name)).toEqual(["Dewi Lestari"]);

    expect(summary.visitsThisWeek.map((v) => v.id)).toEqual(["v1", "v2"]);
    expect(summary.visitsToday.map((v) => v.id)).toEqual(["v2"]);
    expect(summary.upcomingVisits.map((v) => v.id)).toEqual(["v2", "v3"]);
    expect(summary.nextVisitOf("siti")?.id).toBe("v3");

    expect(state.data.records.map((r) => r.id)).toEqual(["r1", "r2", "r3"]);
    expect(summary.readingsOutOfRange.map((r) => r.id)).toEqual(["r1", "r3"]);
    expect(summary.patientsOutOfRange).toBe(2);
    expect(summary.counts).toEqual({ tensi: 2, gulaDarah: 1, keluhan: 0 });
    expect(summary.recordsPerDay).toEqual([0, 0, 0, 0, 1, 1, 1]);
    expect(summary.latestOf("siti", "tensi")?.id).toBe("r1");
    store.stop();
  });

  it("gagal memperbarui: pesan tampil, data terakhir tetap ada", async () => {
    const remote = demoRemote();
    const store = new OverviewStore("c1", remote, () => now);
    await store.start();

    remote.offline = true;
    await store.refresh();
    expect(store.getSnapshot().error).toBe(loadError);
    expect(store.getSnapshot().data.patients).toHaveLength(3);

    remote.offline = false;
    await store.refresh();
    expect(store.getSnapshot().error).toBeNull();
    store.stop();
  });

  it("tanpa internet sejak awal: belum ada data", async () => {
    const remote = demoRemote();
    remote.offline = true;
    const store = new OverviewStore("c1", remote, () => now);
    await store.start();
    expect(store.getSnapshot().updatedAt).toBeNull();
    expect(store.getSnapshot().error).toBe(loadError);
    store.stop();
  });

  it("perubahan beruntun dari Realtime cukup dimuat ulang sekali", async () => {
    vi.useFakeTimers();
    const remote = demoRemote();
    const store = new OverviewStore("c1", remote, () => now);
    await store.start();
    expect(remote.watching).toBe(true);
    expect(remote.loads).toBe(1);

    remote.notify();
    remote.notify();
    remote.notify();
    await vi.advanceTimersByTimeAsync(600);
    expect(remote.loads).toBe(2);

    store.stop();
    expect(remote.watching).toBe(false);
    remote.notify();
    await vi.advanceTimersByTimeAsync(600);
    expect(remote.loads, "sudah berhenti, tidak memuat lagi").toBe(2);
  });
});
