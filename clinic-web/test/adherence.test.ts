import { describe, expect, it } from "vitest";
import {
  adherenceOf,
  consecutiveMissed,
  dosesOnDay,
  dosesOnDayWithStatus,
  indexDoseLogs,
  missedToday,
  scheduleActiveOn,
} from "@/lib/clinic/adherence";
import type { DoseLog, HealthRecord, MedicationSchedule } from "@/lib/clinic/types";
import { patientWarnings } from "@/lib/clinic/warnings";
import { dayFromKey, jakartaDay, jakartaInstant } from "@/lib/time";

// Waktu acuan: Kamis, 10 Desember 2026 pukul 12.00 WIB.
const today = dayFromKey("2026-12-10");
const now = jakartaInstant(today, 12, 0);

const schedule: MedicationSchedule = {
  id: "sch-siti-amlo",
  patientId: "siti",
  medicineId: "med-amlodipin",
  medicineName: "Amlodipin",
  strength: "5 mg",
  doseAmount: 1,
  doseUnit: "tablet",
  times: [{ hour: 7, minute: 0 }],
  startDate: dayFromKey("2026-12-01"),
  endDate: dayFromKey("2026-12-31"),
  instruction: "Sesudah makan",
  note: "",
};

const morningDose = `${"sch-siti-amlo"}|2026-12-10|07:00`;

function log(status: DoseLog["status"], dayKey = "2026-12-10", hour = 7): DoseLog {
  return {
    patientId: "siti",
    doseKey: `sch-siti-amlo|${dayKey}|${String(hour).padStart(2, "0")}:00`,
    status,
    answeredAt: jakartaInstant(dayFromKey(dayKey), hour, 5),
  };
}

describe("jadwal obat dan dosis", () => {
  it("hanya berlaku di antara tanggal mulai dan selesai", () => {
    expect(scheduleActiveOn(schedule, dayFromKey("2026-11-30"))).toBe(false);
    expect(scheduleActiveOn(schedule, dayFromKey("2026-12-01"))).toBe(true);
    expect(scheduleActiveOn(schedule, dayFromKey("2026-12-31"))).toBe(true);
    expect(scheduleActiveOn(schedule, dayFromKey("2027-01-01"))).toBe(false);
  });

  it("membuat kunci dosis dengan format D2/D4 dalam WIB", () => {
    const [dose] = dosesOnDay([schedule], today);
    expect(dose.doseKey).toBe(morningDose);
  });

  it("jam ganda pada satu jadwal hanya dihitung sekali", () => {
    const double = { ...schedule, times: [{ hour: 7, minute: 0 }, { hour: 7, minute: 0 }] };
    expect(dosesOnDay([double], today)).toHaveLength(1);
  });
});

describe("status dosis", () => {
  it("dosis yang sudah lewat 1 jam tanpa jawaban dianggap terlewat", () => {
    const states = dosesOnDayWithStatus([schedule], new Map(), today, now);
    expect(states[0].status).toBe("terlewat");
  });

  it("dosis yang jamnya belum tiba belum dihitung", () => {
    const evening = { ...schedule, times: [{ hour: 19, minute: 0 }] };
    const states = dosesOnDayWithStatus([evening], new Map(), today, now);
    expect(states[0].status).toBe("belum");
  });

  it("jawaban pasien menang atas batas waktu", () => {
    const logs = indexDoseLogs([log("sudah")]);
    const states = dosesOnDayWithStatus([schedule], logs, today, now);
    expect(states[0].status).toBe("sudah");
  });

  it("dosis yang ditunda belum dianggap terlewat selama 1 jam", () => {
    const postponed: DoseLog = {
      patientId: "siti",
      doseKey: morningDose,
      status: "ditunda",
      answeredAt: new Date(now.getTime() - 20 * 60_000),
    };
    const states = dosesOnDayWithStatus([schedule], indexDoseLogs([postponed]), today, now);
    expect(states[0].status).toBe("ditunda");
  });
});

describe("kepatuhan", () => {
  it("memakai persentase dosis final, bukan jumlah hari", () => {
    // Tujuh hari aktif, satu diminum (hari ini), enam terlewat.
    const logs = indexDoseLogs([log("sudah")]);
    const adherence = adherenceOf([schedule], logs, 7, now);
    expect(adherence.taken).toBe(1);
    expect(adherence.total).toBe(7);
    expect(adherence.percent).toBe(14);
  });

  it("belum ada dosis selesai berarti persentase null, bukan 0 palsu", () => {
    const future = { ...schedule, startDate: dayFromKey("2026-12-11") };
    const adherence = adherenceOf([future], new Map(), 7, now);
    expect(adherence.total).toBe(0);
    expect(adherence.percent).toBeNull();
  });

  it("menghitung dosis terlewat hari ini", () => {
    const missed = missedToday([schedule], new Map(), now);
    expect(missed).toHaveLength(1);
  });

  it("menghitung dosis terlewat berturut-turut, termasuk yang tidak pernah dijawab", () => {
    const logs = indexDoseLogs([log("terlewat", "2026-12-09", 7), log("terlewat", "2026-12-10", 7)]);
    // Tujuh hari jadwal aktif tanpa jawaban: semuanya dianggap terlewat.
    expect(consecutiveMissed([schedule], logs, now)).toBe(7);
  });

  it("dosis yang diminum memutus rentetan terlewat", () => {
    const logs = indexDoseLogs([log("sudah", "2026-12-09", 7), log("terlewat", "2026-12-10", 7)]);
    expect(consecutiveMissed([schedule], logs, now)).toBe(1);
  });
});

describe("peringatan pasien", () => {
  const record = (partial: Partial<HealthRecord>): HealthRecord => ({
    id: "rec",
    patientId: "siti",
    type: "tensi",
    time: now,
    systolic: null,
    diastolic: null,
    sugar: null,
    note: "",
    ...partial,
  });

  it("tensi 150/95, gula 210, keluhan kemarin, dan kepatuhan rendah semuanya muncul", () => {
    const warnings = patientWarnings({
      now,
      adherence: { taken: 1, total: 7, percent: 14 },
      missedToday: [],
      consecutiveMissed: 0,
      records: [
        record({ id: "t", type: "tensi", systolic: 150, diastolic: 95 }),
        record({ id: "g", type: "gulaDarah", sugar: 210, time: new Date(now.getTime() - 86_400_000) }),
        record({ id: "k", type: "keluhan", note: "Pusing", time: new Date(now.getTime() - 86_400_000) }),
      ],
      overdueVisitPlace: "RSUD Kota",
      overdueVisitDate: new Date(now.getTime() - 2 * 86_400_000),
    });
    expect(warnings.map((warning) => warning.code)).toEqual(["kepatuhan", "tensi", "gula", "keluhan", "kontrol"]);
  });

  it("angka normal tidak memunculkan peringatan", () => {
    const warnings = patientWarnings({
      now,
      adherence: { taken: 7, total: 7, percent: 100 },
      missedToday: [],
      consecutiveMissed: 0,
      records: [
        record({ id: "t", type: "tensi", systolic: 120, diastolic: 80 }),
        record({ id: "g", type: "gulaDarah", sugar: 120 }),
      ],
    });
    expect(warnings).toHaveLength(0);
  });

  it("catatan lama tidak dipakai sebagai peringatan", () => {
    const old = new Date(now.getTime() - 10 * 86_400_000);
    const warnings = patientWarnings({
      now,
      adherence: { taken: 7, total: 7, percent: 100 },
      missedToday: [],
      consecutiveMissed: 0,
      records: [record({ type: "tensi", systolic: 170, diastolic: 100, time: old })],
    });
    expect(warnings).toHaveLength(0);
  });

  it("tanggal hari ini dihitung menurut WIB", () => {
    // 23.30 WIB tanggal 10 masih hari yang sama walau UTC sudah 16.30.
    const late = jakartaInstant(today, 23, 30);
    expect(jakartaDay(late).getTime()).toBe(today.getTime());
  });
});
