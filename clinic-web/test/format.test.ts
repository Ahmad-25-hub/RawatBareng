import { describe, expect, it } from "vitest";
import { recordLevel, type HealthRecord } from "@/lib/clinic/types";
import {
  daysBetween,
  daysUntilLabel,
  formatDate,
  formatShortDate,
  greeting,
  initialsOf,
  shortName,
  weekStartOf,
  whenLabel,
} from "@/lib/format";

const now = new Date(2026, 11, 9, 10); // Rabu, 9 Desember 2026

describe("format tanggal dan nama", () => {
  it("tanggal dalam bahasa Indonesia", () => {
    expect(formatDate(now)).toBe("Rabu, 9 Desember 2026");
    expect(formatShortDate(now)).toBe("9 Des 2026");
  });

  it("waktu catatan relatif terhadap hari ini", () => {
    expect(whenLabel(new Date(2026, 11, 9, 7, 5), now)).toBe("Hari ini, 07.05");
    expect(whenLabel(new Date(2026, 11, 8, 19, 30), now)).toBe("Kemarin, 19.30");
    expect(whenLabel(new Date(2026, 11, 7, 8, 0), now)).toBe("Sen, 7 Des · 08.00");
  });

  it("sisa hari menuju kontrol", () => {
    expect(daysBetween(now, new Date(2026, 11, 9, 23))).toBe(0);
    expect(daysBetween(now, new Date(2027, 0, 1, 8))).toBe(23);
    expect(daysUntilLabel(0)).toBe("Hari ini");
    expect(daysUntilLabel(1)).toBe("Besok");
    expect(daysUntilLabel(5)).toBe("5 hari lagi");
  });

  it("pekan dimulai hari Senin", () => {
    expect(weekStartOf(now)).toEqual(new Date(2026, 11, 7));
    expect(weekStartOf(new Date(2026, 11, 13, 22))).toEqual(new Date(2026, 11, 7));
    expect(weekStartOf(new Date(2026, 11, 14, 1))).toEqual(new Date(2026, 11, 14));
  });

  it("sapaan menurut jam", () => {
    expect(greeting(new Date(2026, 11, 9, 7))).toBe("Selamat pagi");
    expect(greeting(new Date(2026, 11, 9, 12))).toBe("Selamat siang");
    expect(greeting(new Date(2026, 11, 9, 16))).toBe("Selamat sore");
    expect(greeting(new Date(2026, 11, 9, 20))).toBe("Selamat malam");
  });

  it("nama panggilan dan inisial", () => {
    expect(shortName("Ibu Siti Aminah")).toBe("Ibu Siti");
    expect(shortName("Petugas Klinik")).toBe("Petugas");
    expect(initialsOf("Ibu Siti Aminah")).toBe("SA");
    expect(initialsOf("Pak Budi")).toBe("B");
  });
});

describe("batas tensi dan gula darah (sama dengan aplikasi HP)", () => {
  const base: HealthRecord = {
    id: "r",
    patientId: "p",
    type: "tensi",
    time: now,
    systolic: null,
    diastolic: null,
    sugar: null,
    note: "",
  };
  const tensi = (systolic: number, diastolic: number) => recordLevel({ ...base, systolic, diastolic });
  const gula = (sugar: number) => recordLevel({ ...base, type: "gulaDarah", sugar });

  it("tensi tinggi mulai 140/90, rendah di bawah 90/60", () => {
    expect(tensi(140, 80)).toBe("tinggi");
    expect(tensi(120, 90)).toBe("tinggi");
    expect(tensi(139, 89)).toBe("normal");
    expect(tensi(89, 70)).toBe("rendah");
    expect(tensi(100, 59)).toBe("rendah");
  });

  it("gula darah tinggi mulai 200, rendah di bawah 70, di tengah tidak dinilai", () => {
    expect(gula(200)).toBe("tinggi");
    expect(gula(69)).toBe("rendah");
    expect(gula(120)).toBeNull();
    expect(recordLevel({ ...base, type: "keluhan", note: "Pusing" })).toBeNull();
  });
});
