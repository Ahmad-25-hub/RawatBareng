import { afterEach, describe, expect, it, vi } from "vitest";
import { weekRange } from "@/lib/clinic/agenda";
import type { PatientDetail } from "@/lib/clinic/patient";
import type { PatientRemote } from "@/lib/clinic/patient-remote";
import { PatientDetailStore } from "@/lib/clinic/patient-store";
import { watchTables, type RealtimeDb } from "@/lib/clinic/realtime";
import type { ControlVisit } from "@/lib/clinic/types";
import type { VisitsRemote } from "@/lib/clinic/visits-remote";
import { AgendaStore } from "@/lib/clinic/visits-store";
import { dayFromKey, jakartaInstant } from "@/lib/time";

// Pembaruan langsung (K7): halaman detail pasien dan agenda kontrol ikut
// berubah saat pasien mengubah datanya dari HP.

const now = jakartaInstant(dayFromKey("2026-12-10"), 10, 0); // Kamis

afterEach(() => {
  vi.useRealTimers();
});

/** Klien Supabase palsu yang mencatat langganan Realtime. */
class FakeRealtimeDb {
  channels: { name: string; listeners: { event: string; table: string; filter?: string }[]; subscribed: boolean }[] = [];
  removed: unknown[] = [];

  channel = (name: string) => {
    const record = { name, listeners: [] as { event: string; table: string; filter?: string }[], subscribed: false };
    this.channels.push(record);
    const channel = {
      on(_type: string, options: { event: string; table: string; filter?: string }) {
        record.listeners.push({ event: options.event, table: options.table, filter: options.filter });
        return channel;
      },
      subscribe() {
        record.subscribed = true;
        return channel;
      },
    };
    return channel;
  };

  removeChannel = async (channel: unknown) => {
    this.removed.push(channel);
    return "ok";
  };
}

describe("watchTables", () => {
  it("DELETE didengarkan tanpa filter karena Supabase tidak bisa memfilternya", () => {
    const db = new FakeRealtimeDb();
    const stop = watchTables(
      db as unknown as RealtimeDb,
      "detail-pasien",
      [{ table: "health_records", filter: "patient_id=eq.siti" }, { table: "control_visits" }],
      () => {},
    );

    expect(db.channels).toHaveLength(1);
    expect(db.channels[0].subscribed).toBe(true);
    expect(db.channels[0].listeners).toEqual([
      { event: "INSERT", table: "health_records", filter: "patient_id=eq.siti" },
      { event: "UPDATE", table: "health_records", filter: "patient_id=eq.siti" },
      { event: "DELETE", table: "health_records", filter: undefined },
      { event: "*", table: "control_visits", filter: undefined },
    ]);

    stop();
    expect(db.removed).toHaveLength(1);
  });

  it("setiap langganan memakai nama channel berbeda", () => {
    const db = new FakeRealtimeDb();
    watchTables(db as unknown as RealtimeDb, "agenda-kontrol", [{ table: "control_visits" }], () => {});
    watchTables(db as unknown as RealtimeDb, "agenda-kontrol", [{ table: "control_visits" }], () => {});
    expect(db.channels[0].name).not.toBe(db.channels[1].name);
  });
});

function detailOf(patientId: string): PatientDetail {
  return {
    patient: {
      id: patientId,
      name: "Ibu Siti Aminah",
      email: "siti@demo.com",
      status: "disetujui",
      requestedAt: now,
      approvedAt: now,
    },
    schedules: [],
    doseLogs: [],
    records: [],
    visits: [],
  };
}

class FakePatientRemote implements PatientRemote {
  detail: PatientDetail | null = detailOf("siti");
  loads = 0;
  watchedWith: [string, string] | null = null;
  notify: () => void = () => {};

  async fetchDetail() {
    this.loads++;
    return this.detail;
  }

  watch(clinicId: string, patientId: string, onChange: () => void) {
    this.watchedWith = [clinicId, patientId];
    this.notify = onChange;
    return () => {
      this.watchedWith = null;
    };
  }
}

describe("PatientDetailStore (K7)", () => {
  it("perubahan beruntun dari HP cukup dimuat ulang sekali", async () => {
    vi.useFakeTimers();
    const remote = new FakePatientRemote();
    const store = new PatientDetailStore("c1", "siti", remote, () => now);
    await store.start();
    expect(remote.watchedWith).toEqual(["c1", "siti"]);
    expect(remote.loads).toBe(1);

    remote.notify();
    remote.notify();
    remote.notify();
    await vi.advanceTimersByTimeAsync(600);
    expect(remote.loads).toBe(2);

    store.stop();
    expect(remote.watchedWith).toBeNull();
    remote.notify();
    await vi.advanceTimersByTimeAsync(600);
    expect(remote.loads, "sudah berhenti, tidak memuat lagi").toBe(2);
  });

  it("pasien memutus klinik dari HP: halaman berubah jadi tidak ditemukan", async () => {
    vi.useFakeTimers();
    const remote = new FakePatientRemote();
    const store = new PatientDetailStore("c1", "siti", remote, () => now);
    await store.start();
    expect(store.getSnapshot().data?.patient.id).toBe("siti");

    remote.detail = null;
    remote.notify();
    await vi.advanceTimersByTimeAsync(600);
    expect(store.getSnapshot().data).toBeNull();
    expect(store.getSnapshot().updatedAt).not.toBeNull();
    store.stop();
  });

  it("dibuka lagi setelah ditutup: berlangganan lagi", async () => {
    const remote = new FakePatientRemote();
    const store = new PatientDetailStore("c1", "siti", remote, () => now);
    await store.start();
    store.stop();
    await store.start();
    expect(remote.watchedWith).toEqual(["c1", "siti"]);
    store.stop();
  });
});

class FakeVisitsRemote implements VisitsRemote {
  visits: ControlVisit[] = [];
  ranges: { from: Date; to: Date }[] = [];
  watchedClinic: string | null = null;
  notify: () => void = () => {};

  async fetchRange(from: Date, to: Date) {
    this.ranges.push({ from, to });
    return this.visits.filter((v) => v.date >= from && v.date < to);
  }

  watch(clinicId: string, onChange: () => void) {
    this.watchedClinic = clinicId;
    this.notify = onChange;
    return () => {
      this.watchedClinic = null;
    };
  }
}

function visitOn(day: string): ControlVisit {
  return {
    id: `v-${day}`,
    patientId: "siti",
    date: jakartaInstant(dayFromKey(day), 9, 0),
    place: "RSUD Kota",
    doctor: "dr. Hendra",
    note: "",
    referralReady: false,
    done: false,
    clinicId: null,
    clinicName: null,
  };
}

describe("AgendaStore (K7)", () => {
  it("jadwal baru dari HP pasien muncul tanpa dimuat ulang manual", async () => {
    vi.useFakeTimers();
    const remote = new FakeVisitsRemote();
    const store = new AgendaStore("c1", remote, () => now);
    await store.start();
    expect(remote.watchedClinic).toBe("c1");
    expect(store.getSnapshot().visits).toHaveLength(0);

    remote.visits.push(visitOn("2026-12-11"));
    remote.notify();
    remote.notify();
    await vi.advanceTimersByTimeAsync(600);
    expect(store.getSnapshot().visits).toHaveLength(1);
    expect(remote.ranges).toHaveLength(2);

    store.stop();
    expect(remote.watchedClinic).toBeNull();
  });

  it("memuat ulang pekan yang sedang dibuka, bukan pekan ini", async () => {
    vi.useFakeTimers();
    const remote = new FakeVisitsRemote();
    const store = new AgendaStore("c1", remote, () => now);
    await store.start();
    const nextWeek = dayFromKey("2026-12-14");
    await store.goToWeek(nextWeek);

    remote.notify();
    await vi.advanceTimersByTimeAsync(600);
    expect(remote.ranges.at(-1)).toEqual(weekRange(nextWeek));
    store.stop();
  });
});
