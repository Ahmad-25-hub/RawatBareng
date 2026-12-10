import { describe, expect, it } from "vitest";
import { nextVisitOf, unconfirmedVisits } from "@/lib/clinic/agenda";
import { alertsFor, NO_FACTS, type AlertKind } from "@/lib/clinic/alerts";
import { loadOverview, type OverviewData } from "@/lib/clinic/overview";
import { summarizePatient } from "@/lib/clinic/patient";
import {
  buildPatientRows,
  followUpRows,
  matchesFilter,
  matchesQuery,
  sortRows,
  type PatientRow,
} from "@/lib/clinic/patient-list";
import type {
  ClinicPatient,
  ControlVisit,
  DoseLog,
  DoseStatus,
  HealthRecord,
  MedicationSchedule,
} from "@/lib/clinic/types";
import type { PatientWarning } from "@/lib/clinic/warnings";
import { dayFromKey, jakartaInstant } from "@/lib/time";
import { FakeOverviewRemote } from "./fakes";

// Semua waktu dalam WIB, jadi tes tidak bergantung pada zona waktu komputer.
const december = (day: number) => dayFromKey(`2026-12-${String(day).padStart(2, "0")}`);
const at = (day: number, hour: number, minute = 0) => jakartaInstant(december(day), hour, minute);

// Rabu, 9 Desember 2026 pukul 10.00 WIB.
const now = at(9, 10);

function patient(id: string, name: string, approved = true): ClinicPatient {
  return {
    id,
    name,
    email: `${id}@demo.com`,
    status: approved ? "disetujui" : "menunggu",
    requestedAt: at(1, 10),
    approvedAt: approved ? at(1, 12) : null,
  };
}

function schedule(id: string, patientId: string, medicineName: string, times: [number, number][]): MedicationSchedule {
  return {
    id,
    patientId,
    medicineId: `med-${id}`,
    medicineName,
    strength: "5 mg",
    doseAmount: 1,
    doseUnit: "tablet",
    times: times.map(([hour, minute]) => ({ hour, minute })),
    startDate: dayFromKey("2026-11-01"),
    endDate: dayFromKey("2027-01-31"),
    instruction: "",
    note: "",
  };
}

/** Jawaban untuk dosis jam [hour] tanggal [day], dijawab 5 menit setelahnya. */
function log(patientId: string, scheduleId: string, day: number, hour: number, status: DoseStatus): DoseLog {
  const key = `${scheduleId}|2026-12-${String(day).padStart(2, "0")}|${String(hour).padStart(2, "0")}:00`;
  return { patientId, doseKey: key, status, answeredAt: at(day, hour, 5) };
}

function record(id: string, patientId: string, time: Date, values: Partial<HealthRecord>): HealthRecord {
  return { id, patientId, type: "tensi", time, systolic: null, diastolic: null, sugar: null, note: "", ...values };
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

/**
 * - Siti: tensi tinggi hari ini, Metformin pagi ini tidak dijawab, keluhan 2 hari lalu,
 *   kontrol 1 Des belum ditandai selesai. Kepatuhan 18/20 = 90%.
 * - Budi: gula darah rendah kemarin, tensi terakhir normal, kepatuhan 5/7 = 71%.
 * - Andi: obat malam 7 dan 8 Des tidak dijawab (2 kali berturut-turut), kepatuhan 4/6 = 67%.
 * - Dewi: belum menyetujui klinik.
 */
function scenario() {
  const remote = new FakeOverviewRemote();
  remote.patients = [
    patient("siti", "Ibu Siti Aminah"),
    patient("budi", "Pak Budi Santoso"),
    patient("andi", "Andi Wijaya"),
    patient("dewi", "Dewi Lestari", false),
  ];
  remote.schedules = [
    schedule("sch-siti-amlo", "siti", "Amlodipin", [[7, 0]]),
    schedule("sch-siti-met", "siti", "Metformin", [[7, 0], [19, 0]]),
    schedule("sch-budi-gli", "budi", "Glimepirid", [[8, 0]]),
    schedule("sch-andi-cap", "andi", "Captopril", [[19, 0]]),
    schedule("sch-dewi-x", "dewi", "Rahasia", [[7, 0]]),
  ];

  for (let day = 3; day <= 9; day++) {
    remote.doseLogs.push(log("siti", "sch-siti-amlo", day, 7, "sudah"));
    if (day < 9) {
      remote.doseLogs.push(log("siti", "sch-siti-met", day, 7, "sudah"));
      remote.doseLogs.push(log("siti", "sch-siti-met", day, 19, day === 8 ? "dilewati" : "sudah"));
    }
    if (day <= 6 || day === 9) remote.doseLogs.push(log("budi", "sch-budi-gli", day, 8, "sudah"));
    if (day <= 6) remote.doseLogs.push(log("andi", "sch-andi-cap", day, 19, "sudah"));
  }
  remote.doseLogs.push(log("dewi", "sch-dewi-x", 9, 7, "sudah"));

  remote.records = [
    record("t-siti", "siti", at(9, 7, 15), { systolic: 150, diastolic: 95 }),
    record("k-siti", "siti", at(7, 8), { type: "keluhan", note: "Agak pusing" }),
    record("k-siti-lama", "siti", at(5, 8), { type: "keluhan", note: "Sudah lewat 4 hari" }),
    record("t-budi-1", "budi", at(8, 7), { systolic: 150, diastolic: 95 }),
    record("t-budi-2", "budi", at(9, 7), { systolic: 120, diastolic: 80 }),
    record("g-budi", "budi", at(8, 12, 30), { type: "gulaDarah", sugar: 65 }),
  ];
  remote.visits = [
    visit("v-siti-lewat", "siti", at(1, 9)),
    visit("v-siti-selesai", "siti", at(2, 9), true),
    visit("v-siti-depan", "siti", at(14, 8)),
    visit("v-budi-lama", "budi", jakartaInstant(dayFromKey("2026-10-01"), 9, 0)), // lebih dari 30 hari lalu
  ];
  return remote;
}

async function scenarioRows() {
  const data = await loadOverview(scenario(), "c1", now);
  return { data, rows: buildPatientRows(data, now) };
}

const rowOf = (rows: PatientRow[], id: string) => rows.find((row) => row.patient.id === id)!;
const ids = (rows: PatientRow[]) => rows.map((row) => row.patient.id);

describe("baris daftar pasien (K2)", () => {
  it("kepatuhan, dosis hari ini, tensi terakhir, dan kontrol berikutnya", async () => {
    const { rows } = await scenarioRows();
    const siti = rowOf(rows, "siti");
    expect(siti.adherence).toEqual({ taken: 18, total: 20, percent: 90 });
    expect(siti.dosesToday).toBe(3);
    expect(siti.missedToday).toBe(1);
    expect(siti.lastTensi?.id).toBe("t-siti");
    expect(siti.nextVisit?.id).toBe("v-siti-depan");
    expect(rowOf(rows, "budi").adherence?.percent).toBe(71);
    expect(rowOf(rows, "budi").nextVisit, "jadwal lama yang lewat bukan jadwal berikutnya").toBeUndefined();
    expect(rowOf(rows, "andi").adherence).toEqual({ taken: 4, total: 6, percent: 67 });
  });

  it("pasien yang belum menyetujui tidak dinilai, dan datanya tidak ikut dimuat", async () => {
    const { data, rows } = await scenarioRows();
    const dewi = rowOf(rows, "dewi");
    expect(dewi.approved).toBe(false);
    expect(dewi.adherence).toBeNull();
    expect(dewi.alerts).toEqual([]);
    expect(data.schedules.some((s) => s.patientId === "dewi")).toBe(false);
    expect(data.doseLogs.some((l) => l.patientId === "dewi")).toBe(false);
  });
});

describe("perlu ditindaklanjuti (K3)", () => {
  it("peringatan Ibu Siti, paling mendesak lebih dulu", async () => {
    const { rows } = await scenarioRows();
    const siti = rowOf(rows, "siti");
    expect(siti.alerts.map((a) => a.kind)).toEqual(["tensi", "dosisTerlewat", "keluhanBaru", "kontrolBelumSelesai"]);
    expect(siti.alerts.map((a) => a.title)).toEqual([
      "Tensi tinggi",
      "Dosis terlewat",
      "Keluhan baru",
      "Kontrol belum dikonfirmasi",
    ]);
    expect(siti.alerts[0].detail).toBe("150/95 mmHg · Hari ini, 07.15");
    expect(siti.alerts[1].detail).toBe("Hari ini tidak dijawab: Metformin 5 mg (07.00)");
    expect(siti.alerts[2].detail, "keluhan 4 hari lalu tidak dihitung").toBe("“Agak pusing” · Sen, 7 Des · 08.00");
    expect(siti.alerts[3].detail).toBe("RSUD Kota · Sel, 1 Des, belum ditandai selesai");
  });

  it("tensi terakhir normal tidak memicu peringatan; gula rendah dan kepatuhan rendah memicu", async () => {
    const { rows } = await scenarioRows();
    const budi = rowOf(rows, "budi");
    expect(budi.lastTensi?.id).toBe("t-budi-2");
    expect(budi.alerts.map((a) => a.title)).toEqual(["Gula darah rendah", "Kepatuhan rendah"]);
    expect(budi.alerts[1].detail).toBe("71% obat diminum dalam 7 hari (5 dari 7 dosis)");
  });

  it("2 dosis berturut-turut tidak dijawab; dosis malam ini yang belum tiba tidak memutus", async () => {
    const { rows } = await scenarioRows();
    const [missed] = rowOf(rows, "andi").alerts;
    expect(missed.kind).toBe("dosisTerlewat");
    expect(missed.detail).toBe("2 dosis berturut-turut tidak dijawab, terakhir Captopril 5 mg (Kemarin, 19.00)");
  });

  it("urutan: peringatan terberat, lalu jumlah bobot", async () => {
    const { rows } = await scenarioRows();
    expect(ids(followUpRows(rows))).toEqual(["siti", "budi", "andi"]);
  });

  it("pasien tanpa masalah tidak punya peringatan", () => {
    expect(alertsFor({ ...NO_FACTS, now })).toEqual([]);
  });
});

describe("daftar dan detail pasien (K4) menunjukkan angka yang sama", () => {
  const KIND_OF: Record<PatientWarning["code"], AlertKind> = {
    tensi: "tensi",
    gula: "gulaDarah",
    dosis: "dosisTerlewat",
    keluhan: "keluhanBaru",
    kepatuhan: "kepatuhanRendah",
    kontrol: "kontrolBelumSelesai",
  };

  function detailOf(data: OverviewData, row: PatientRow) {
    const id = row.patient.id;
    return summarizePatient(
      {
        patient: row.patient,
        schedules: data.schedules.filter((s) => s.patientId === id),
        doseLogs: data.doseLogs.filter((l) => l.patientId === id),
        records: data.records.filter((r) => r.patientId === id),
        visits: data.visits.filter((v) => v.patientId === id),
      },
      now,
    );
  }

  it("kepatuhan, dosis terlewat, kontrol berikutnya, dan jenis peringatan", async () => {
    const { data, rows } = await scenarioRows();
    for (const row of rows.filter((r) => r.approved)) {
      const summary = detailOf(data, row);
      const name = row.patient.name;
      expect(row.adherence, name).toEqual(summary.adherenceWeek);
      expect(row.missedToday, name).toBe(summary.missedToday.length);
      expect(row.nextVisit?.id, name).toBe(summary.nextVisit?.id);
      expect(row.alerts.map((a) => a.kind).sort(), name).toEqual(
        summary.warnings.map((w) => KIND_OF[w.code]).sort(),
      );
    }
  });
});

describe("jadwal kontrol dinilai per hari (WIB)", () => {
  const today = december(9);

  it("jadwal hari ini (hanya tanggal, jam 00.00) belum lewat dan menjadi jadwal berikutnya", () => {
    const visits = [visit("hari-ini", "p", jakartaInstant(today, 0, 0)), visit("besok", "p", at(10, 9))];
    expect(nextVisitOf(visits, now)?.id).toBe("hari-ini");
    expect(unconfirmedVisits(visits, now)).toEqual([]);
  });

  it("yang lewat sampai 30 hari dan belum selesai perlu dikonfirmasi, terbaru dulu", () => {
    const visits = [
      visit("31-hari", "p", jakartaInstant(dayFromKey("2026-11-08"), 9, 0)),
      visit("30-hari", "p", jakartaInstant(dayFromKey("2026-11-09"), 9, 0)),
      visit("kemarin", "p", at(8, 23, 30)),
      visit("selesai", "p", at(7, 9), true),
    ];
    expect(unconfirmedVisits(visits, now).map((v) => v.id)).toEqual(["kemarin", "30-hari"]);
    expect(nextVisitOf(visits, now)).toBeNull();
  });
});

describe("daftar pasien (K2)", () => {
  it("filter dan pencarian", async () => {
    const { rows } = await scenarioRows();
    // Urutan bawaan sama dengan data beranda: yang disetujui dulu, lalu menurut nama.
    expect(ids(rows)).toEqual(["andi", "siti", "budi", "dewi"]);
    expect(ids(rows.filter((r) => matchesFilter(r, "peringatan")))).toEqual(["andi", "siti", "budi"]);
    expect(ids(rows.filter((r) => matchesFilter(r, "menunggu")))).toEqual(["dewi"]);
    expect(ids(rows.filter((r) => matchesQuery(r, "SITI")))).toEqual(["siti"]);
    expect(ids(rows.filter((r) => matchesQuery(r, " pak  budi ")))).toEqual(["budi"]);
    expect(ids(rows.filter((r) => matchesQuery(r, "andi@demo")))).toEqual(["andi"]);
    expect(rows.filter((r) => matchesQuery(r, "tidak ada"))).toEqual([]);
  });

  it("pengurutan; data yang belum ada selalu di bawah", async () => {
    const { rows } = await scenarioRows();
    expect(ids(sortRows(rows, "peringatan", "turun"))).toEqual(["siti", "budi", "andi", "dewi"]);
    expect(ids(sortRows(rows, "nama", "naik"))).toEqual(["andi", "dewi", "siti", "budi"]);
    expect(ids(sortRows(rows, "kepatuhan", "naik"))).toEqual(["andi", "budi", "siti", "dewi"]);
    expect(ids(sortRows(rows, "kepatuhan", "turun"))).toEqual(["siti", "budi", "andi", "dewi"]);
    expect(ids(sortRows(rows, "terlewat", "turun"))).toEqual(["siti", "andi", "budi", "dewi"]);
    expect(ids(sortRows(rows, "tensi", "turun"))).toEqual(["siti", "budi", "andi", "dewi"]);
    expect(ids(sortRows(rows, "kontrol", "naik"))).toEqual(["siti", "andi", "budi", "dewi"]);
  });
});
