import { describe, expect, it } from "vitest";
import {
  agendaWeek,
  EMPTY_VISIT_FORM,
  formFromVisit,
  hasErrors,
  validateVisitForm,
  visitInstantOf,
  visitStatus,
  weekLabel,
  weekOf,
  type VisitFormInput,
} from "@/lib/clinic/agenda";
import type { ControlVisit } from "@/lib/clinic/types";
import { dayFromKey, formatInstantTime, jakartaInstant } from "@/lib/time";

const today = dayFromKey("2026-12-10"); // Kamis
const now = jakartaInstant(today, 12, 0);

function visit(partial: Partial<ControlVisit> & { date: Date }): ControlVisit {
  return {
    id: "v1",
    patientId: "siti",
    place: "RSUD Kota",
    doctor: "dr. Hendra",
    note: "",
    referralReady: false,
    done: false,
    clinicId: "klinik-1",
    clinicName: "Klinik Sehat Bersama",
    ...partial,
  };
}

const approved = new Set(["siti", "budi"]);

function form(partial: Partial<VisitFormInput> = {}): VisitFormInput {
  return {
    ...EMPTY_VISIT_FORM,
    patientId: "siti",
    date: "2026-12-12",
    time: "09:30",
    place: "RSUD Kota",
    ...partial,
  };
}

describe("status jadwal kontrol", () => {
  it("akan datang, hari ini, terlewat, dan selesai", () => {
    expect(visitStatus(visit({ date: jakartaInstant(dayFromKey("2026-12-12"), 9, 0) }), now)).toBe("akan-datang");
    expect(visitStatus(visit({ date: jakartaInstant(today, 15, 0) }), now)).toBe("hari-ini");
    expect(visitStatus(visit({ date: jakartaInstant(dayFromKey("2026-12-09"), 9, 0) }), now)).toBe("terlewat");
    expect(visitStatus(visit({ date: jakartaInstant(dayFromKey("2026-12-09"), 9, 0), done: true }), now)).toBe(
      "selesai",
    );
  });
});

describe("agenda mingguan", () => {
  const weekStart = weekOf(today); // Senin 7 Des 2026

  it("selalu tujuh hari Senin sampai Minggu", () => {
    const days = agendaWeek([], weekStart, now);
    expect(days).toHaveLength(7);
    expect(days[0].weekday).toBe("Senin");
    expect(days[6].weekday).toBe("Minggu");
  });

  it("mengelompokkan jadwal per hari WIB dan mengurutkan menurut jam", () => {
    const days = agendaWeek(
      [
        visit({ id: "a", date: jakartaInstant(dayFromKey("2026-12-12"), 14, 0) }),
        visit({ id: "b", date: jakartaInstant(dayFromKey("2026-12-12"), 9, 0) }),
        visit({ id: "c", date: jakartaInstant(today, 8, 0) }),
      ],
      weekStart,
      now,
    );
    const saturday = days[5];
    expect(saturday.shortWeekday).toBe("Sab");
    expect(saturday.visits.map((item) => item.id)).toEqual(["b", "a"]);
    expect(days[3].isToday).toBe(true);
    expect(days[3].visits.map((item) => item.id)).toEqual(["c"]);
  });

  it("pekan yang melintasi bulan ditulis lengkap", () => {
    expect(weekLabel(dayFromKey("2026-12-07"))).toBe("7 – 13 Desember 2026");
    expect(weekLabel(dayFromKey("2026-12-28"))).toBe("28 Des – 3 Januari 2027");
  });

  it("jam dan tanggal isian menjadi saat WIB", () => {
    const instant = visitInstantOf({ date: "2026-12-12", time: "09:30" });
    expect(instant).not.toBeNull();
    expect(formatInstantTime(instant as Date)).toBe("09.30");
  });
});

describe("validasi formulir jadwal", () => {
  const context = { approvedPatientIds: approved, now, editing: false };

  it("isian lengkap tidak menghasilkan kesalahan", () => {
    expect(hasErrors(validateVisitForm(form(), context))).toBe(false);
  });

  it("pasien, tanggal, jam, dan tempat wajib diisi", () => {
    const errors = validateVisitForm(form({ patientId: "", date: "", time: "", place: "  " }), context);
    expect(errors.patientId).toBeTruthy();
    expect(errors.date).toBeTruthy();
    expect(errors.time).toBeTruthy();
    expect(errors.place).toBeTruthy();
  });

  it("pasien yang belum menyetujui tautan ditolak", () => {
    const errors = validateVisitForm(form({ patientId: "rina" }), context);
    expect(errors.patientId).toContain("menyetujui");
  });

  it("jadwal baru tidak boleh di masa lalu, tetapi jadwal lama boleh diubah", () => {
    expect(validateVisitForm(form({ date: "2026-12-01" }), context).date).toBeTruthy();
    expect(validateVisitForm(form({ date: "2026-12-01" }), { ...context, editing: true }).date).toBeUndefined();
  });

  it("hari ini tetap boleh dipilih", () => {
    expect(validateVisitForm(form({ date: "2026-12-10" }), context).date).toBeUndefined();
  });

  it("format jam harus 24 jam", () => {
    expect(validateVisitForm(form({ time: "25:00" }), context).time).toBeTruthy();
    expect(validateVisitForm(form({ time: "9:30" }), context).time).toBeTruthy();
    expect(validateVisitForm(form({ time: "09:30" }), context).time).toBeUndefined();
  });

  it("tempat yang terlalu panjang ditolak", () => {
    expect(validateVisitForm(form({ place: "x".repeat(200) }), context).place).toBeTruthy();
  });
});

describe("nilai awal formulir dari jadwal", () => {
  it("tanggal, jam, dan isian lain ikut terisi dalam WIB", () => {
    const source = visit({
      date: jakartaInstant(dayFromKey("2026-12-12"), 9, 30),
      place: "Klinik Sehat Bersama",
      doctor: "dr. Hendra",
      note: "Bawa buku kontrol",
      done: true,
    });
    const value = formFromVisit(source);
    expect(value).toMatchObject({
      patientId: "siti",
      date: "2026-12-12",
      time: "09:30",
      place: "Klinik Sehat Bersama",
      doctor: "dr. Hendra",
      note: "Bawa buku kontrol",
      done: true,
    });
  });
});
