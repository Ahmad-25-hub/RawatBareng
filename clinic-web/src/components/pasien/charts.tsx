"use client";

import {
  CartesianGrid,
  Line,
  LineChart,
  ReferenceLine,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";
import { BLOOD_PRESSURE, BLOOD_SUGAR } from "@/lib/constants";
import type { HealthRecord } from "@/lib/clinic/types";
import { formatInstantDateTime, formatInstantTime, shortMonthName, jakartaDay } from "@/lib/time";

// Grafik tensi dan gula darah memakai recharts. Garis putus-putus menandai
// ambang yang sama dengan aplikasi HP (lib/constants.ts).

interface Point {
  label: string;
  full: string;
  systolic?: number;
  diastolic?: number;
  sugar?: number;
}

const axisStyle = { fontSize: 12, fill: "#8b88a2" } as const;

function pointLabel(record: HealthRecord): string {
  const day = jakartaDay(record.time);
  return `${day.getUTCDate()} ${shortMonthName(day)}`;
}

function tensiPoints(records: HealthRecord[]): Point[] {
  return records
    .filter((record) => record.type === "tensi" && record.systolic !== null && record.diastolic !== null)
    .map((record) => ({
      label: pointLabel(record),
      full: formatInstantDateTime(record.time),
      systolic: record.systolic ?? undefined,
      diastolic: record.diastolic ?? undefined,
    }))
    .reverse();
}

function sugarPoints(records: HealthRecord[]): Point[] {
  return records
    .filter((record) => record.type === "gulaDarah" && record.sugar !== null)
    .map((record) => ({
      label: pointLabel(record),
      full: `${formatInstantDateTime(record.time)} Â· ${formatInstantTime(record.time)}`,
      sugar: record.sugar ?? undefined,
    }))
    .reverse();
}

const tooltipStyle = {
  borderRadius: 12,
  border: "1px solid #e9e7f1",
  boxShadow: "0 12px 32px rgb(23 20 43 / 0.10)",
  fontSize: 12.5,
  padding: "8px 10px",
};

export function TensiChart({ records }: { records: HealthRecord[] }) {
  const data = tensiPoints(records);
  if (data.length === 0) return null;

  return (
    <div className="w-full">
      <div className="flex flex-wrap items-center gap-4 px-3 pb-1 text-[11.5px] font-semibold text-muted">
        <span className="flex items-center gap-1.5">
          <span aria-hidden className="h-[3px] w-4 rounded-full bg-primary" />
          Sistol
        </span>
        <span className="flex items-center gap-1.5">
          <span aria-hidden className="h-[3px] w-4 rounded-full bg-info" />
          Diastol
        </span>
        <span className="flex items-center gap-1.5">
          <span aria-hidden className="h-[3px] w-4 rounded-full bg-danger/60" />
          Ambang 140/90
        </span>
      </div>
      <div className="w-full" style={{ height: 240 }} role="img" aria-label="Grafik tensi sistol dan diastol">
        <ResponsiveContainer width="100%" height="100%">
          <LineChart data={data} margin={{ top: 10, right: 14, bottom: 0, left: -14 }}>
            <CartesianGrid stroke="#efeef5" vertical={false} />
            <XAxis dataKey="label" tick={axisStyle} tickLine={false} axisLine={{ stroke: "#e9e7f1" }} minTickGap={16} />
            <YAxis
              domain={[40, 200]}
              ticks={[40, 90, 140, 200]}
              tick={axisStyle}
              tickLine={false}
              axisLine={false}
              width={44}
            />
            <Tooltip
              contentStyle={tooltipStyle}
              labelFormatter={(_, payload) => (payload?.[0]?.payload as Point | undefined)?.full ?? ""}
              formatter={(value, name) => [`${value} mmHg`, String(name)]}
            />
            <ReferenceLine y={BLOOD_PRESSURE.highSystolic} stroke="#e5484d" strokeDasharray="5 4" strokeOpacity={0.7} />
            <ReferenceLine y={BLOOD_PRESSURE.highDiastolic} stroke="#e5484d" strokeDasharray="5 4" strokeOpacity={0.45} />
            <ReferenceLine y={BLOOD_PRESSURE.lowSystolic} stroke="#d97706" strokeDasharray="5 4" strokeOpacity={0.6} />
            <Line
              type="monotone"
              dataKey="systolic"
              name="Sistol"
              stroke="#7c5cfc"
              strokeWidth={2.4}
              dot={{ r: 3, strokeWidth: 0, fill: "#7c5cfc" }}
              activeDot={{ r: 5 }}
              connectNulls
            />
            <Line
              type="monotone"
              dataKey="diastolic"
              name="Diastol"
              stroke="#3b6ff5"
              strokeWidth={2.4}
              dot={{ r: 3, strokeWidth: 0, fill: "#3b6ff5" }}
              activeDot={{ r: 5 }}
              connectNulls
            />
          </LineChart>
        </ResponsiveContainer>
      </div>
    </div>
  );
}

export function SugarChart({ records }: { records: HealthRecord[] }) {
  const data = sugarPoints(records);
  if (data.length === 0) return null;

  return (
    <div className="w-full">
      <div className="flex flex-wrap items-center gap-4 px-3 pb-1 text-[11.5px] font-semibold text-muted">
        <span className="flex items-center gap-1.5">
          <span aria-hidden className="h-[3px] w-4 rounded-full bg-magenta" />
          Gula darah
        </span>
        <span className="flex items-center gap-1.5">
          <span aria-hidden className="h-[3px] w-4 rounded-full bg-danger/60" />
          Ambang 200 / 70
        </span>
      </div>
      <div className="w-full" style={{ height: 240 }} role="img" aria-label="Grafik gula darah">
        <ResponsiveContainer width="100%" height="100%">
          <LineChart data={data} margin={{ top: 10, right: 14, bottom: 0, left: -14 }}>
            <CartesianGrid stroke="#efeef5" vertical={false} />
            <XAxis dataKey="label" tick={axisStyle} tickLine={false} axisLine={{ stroke: "#e9e7f1" }} minTickGap={16} />
            <YAxis
              domain={[0, 320]}
              ticks={[0, 70, 200, 320]}
              tick={axisStyle}
              tickLine={false}
              axisLine={false}
              width={44}
            />
            <Tooltip
              contentStyle={tooltipStyle}
              labelFormatter={(_, payload) => (payload?.[0]?.payload as Point | undefined)?.full ?? ""}
              formatter={(value) => [`${value} mg/dL`, "Gula darah"]}
            />
            <ReferenceLine y={BLOOD_SUGAR.high} stroke="#e5484d" strokeDasharray="5 4" strokeOpacity={0.7} />
            <ReferenceLine y={BLOOD_SUGAR.low} stroke="#d97706" strokeDasharray="5 4" strokeOpacity={0.6} />
            <Line
              type="monotone"
              dataKey="sugar"
              name="Gula darah"
              stroke="#db4f95"
              strokeWidth={2.4}
              dot={{ r: 3, strokeWidth: 0, fill: "#db4f95" }}
              activeDot={{ r: 5 }}
              connectNulls
            />
          </LineChart>
        </ResponsiveContainer>
      </div>
    </div>
  );
}

