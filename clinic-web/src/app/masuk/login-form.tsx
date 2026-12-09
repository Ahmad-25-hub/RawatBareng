"use client";

import { ArrowRight, AtSign, Eye, EyeOff, FlaskConical, LoaderCircle, LockKeyhole, ShieldCheck, Smartphone } from "lucide-react";
import { useActionState, useState, useSyncExternalStore, type ComponentProps, type ReactNode } from "react";
import { buttonClass, cn, ErrorBanner, IconTile, Pill } from "@/components/ui";
import { configMessage, rejectMessage, validateLogin } from "@/lib/auth/messages";
import { DEMO_ACCOUNT } from "@/lib/demo";
import { login, type LoginState } from "./actions";

const INITIAL: LoginState = { error: null, attempt: 0 };

/** Isian kosong atau email salah format langsung dijawab tanpa ke server. */
async function submit(previous: LoginState, formData: FormData): Promise<LoginState> {
  const invalid = validateLogin(String(formData.get("email") ?? ""), String(formData.get("password") ?? ""));
  if (invalid) return { error: invalid, attempt: previous.attempt + 1 };
  return login(previous, formData);
}

export function LoginForm({ configMissing }: { configMissing: boolean }) {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [hidden, setHidden] = useState(true);
  // Pesan disembunyikan setelah akun demo diisi, sampai formulir dikirim lagi.
  const [dismissedAt, setDismissedAt] = useState(-1);
  const [state, formAction, pending] = useActionState(submit, INITIAL);
  const notice = useRejectNotice();

  const initialNotice = configMissing ? configMessage : notice;
  const error =
    state.attempt === dismissedAt ? null : (state.error ?? (state.attempt === 0 ? initialNotice : null));

  function fillDemoAccount() {
    setEmail(DEMO_ACCOUNT.email);
    setPassword(DEMO_ACCOUNT.password);
    setDismissedAt(state.attempt);
  }

  return (
    <form action={formAction} noValidate>
      <Pill tone="primary" icon={ShieldCheck}>
        Khusus petugas klinik
      </Pill>
      <h1 className="mt-[18px] text-[30px] leading-[1.15] font-extrabold tracking-[-0.02em]">Masuk ke dashboard</h1>
      <p className="mt-2.5 text-[15px] leading-relaxed text-muted">
        Gunakan akun petugas yang dibuat oleh admin RawatBareng untuk klinik Anda.
      </p>

      <div className="mt-8 space-y-[18px]">
        <Field label="Email" icon={<AtSign />}>
          <input
            name="email"
            type="email"
            inputMode="email"
            autoComplete="username"
            placeholder="petugas@klinik.com"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            readOnly={pending}
            className={INPUT}
          />
        </Field>
        <Field
          label="Kata sandi"
          icon={<LockKeyhole />}
          trailing={
            <button
              type="button"
              onClick={() => setHidden((value) => !value)}
              aria-label={hidden ? "Tampilkan kata sandi" : "Sembunyikan kata sandi"}
              title={hidden ? "Tampilkan kata sandi" : "Sembunyikan kata sandi"}
              className="mr-1.5 inline-flex size-9 items-center justify-center rounded-lg text-muted transition-colors hover:bg-ink/[0.05] hover:text-ink"
            >
              {hidden ? <Eye className="size-[19px]" /> : <EyeOff className="size-[19px]" />}
            </button>
          }
        >
          <input
            name="password"
            type={hidden ? "password" : "text"}
            autoComplete="current-password"
            placeholder="Masukkan kata sandi"
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            readOnly={pending}
            className={cn(INPUT, "pr-12")}
          />
        </Field>
      </div>

      <div aria-live="polite">
        {error && (
          <div className="animate-enter pt-4">
            <ErrorBanner>{error}</ErrorBanner>
          </div>
        )}
      </div>

      <button type="submit" disabled={pending} className={buttonClass("primary", "lg", "mt-6 w-full")}>
        {pending ? (
          <>
            <LoaderCircle className="size-4 animate-spin" />
            Memeriksa akun…
          </>
        ) : (
          <>
            Masuk
            <ArrowRight className="size-[18px]" />
          </>
        )}
      </button>

      <div className="mt-7 flex items-center gap-3 rounded-[14px] border border-line bg-sheet py-3 pr-2 pl-3.5">
        <IconTile icon={FlaskConical} tone="warn" size={34} />
        <div className="min-w-0 flex-1">
          <p className="text-[13.5px] font-bold">Akun demo</p>
          <p className="truncate text-[12.5px] text-muted">
            {DEMO_ACCOUNT.email} · {DEMO_ACCOUNT.clinic}
          </p>
        </div>
        <button
          type="button"
          onClick={fillDemoAccount}
          disabled={pending}
          className={buttonClass("ghost", "sm", "text-primary hover:bg-primary/[0.07] hover:text-primary-dark")}
        >
          Isi otomatis
        </button>
      </div>

      <p className="mt-8 flex gap-2.5 text-[13px] leading-normal text-muted">
        <Smartphone className="size-[18px] shrink-0" />
        <span>
          <strong className="font-bold text-ink-soft">Pasien atau keluarga? </strong>
          Gunakan aplikasi RawatBareng di HP Android.
        </span>
      </p>
    </form>
  );
}

const INPUT =
  "h-12 w-full rounded-xl border border-line-strong bg-white pr-4 pl-11 text-[14.5px] font-semibold text-ink shadow-card transition-[border-color,box-shadow] placeholder:font-medium placeholder:text-faint hover:border-faint focus:border-primary focus:shadow-[0_0_0_4px_rgb(124_92_252/0.12)] focus-visible:outline-none read-only:bg-sheet";

function Field({
  label,
  icon,
  trailing,
  children,
}: {
  label: string;
  icon: ReactNode;
  trailing?: ReactNode;
  children: ReactNode;
} & Omit<ComponentProps<"label">, "children">) {
  return (
    <label className="block">
      <span className="mb-2 block text-[13.5px] font-bold text-ink-soft">{label}</span>
      <span className="relative flex items-center [&>svg]:pointer-events-none [&>svg]:absolute [&>svg]:left-3.5 [&>svg]:size-[19px] [&>svg]:text-muted">
        {icon}
        {children}
        {trailing && <span className="absolute right-0">{trailing}</span>}
      </span>
    </label>
  );
}

const noSubscription = () => () => {};

/** Pesan dari /masuk?alasan=…, misalnya sesi lama ternyata akun keluarga. */
function useRejectNotice(): string | null {
  const reason = useSyncExternalStore(
    noSubscription,
    () => new URLSearchParams(window.location.search).get("alasan"),
    () => null,
  );
  return rejectMessage(reason);
}
