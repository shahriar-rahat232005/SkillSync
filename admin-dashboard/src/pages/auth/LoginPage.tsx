import { useState } from "react";

import type { FormEvent } from "react";

import { motion } from "framer-motion";

import {
  ShieldCheck,
  Layers3,
  LayoutDashboard,
  UsersRound,
  Flag,
  LockKeyhole,
  Eye,
  EyeOff,
  LoaderCircle,
  AlertCircle,
  ArrowRight,
} from "lucide-react";

import { useAuth } from "../../hooks/useAuth";

const copyrightYear = new Date().getFullYear();

const features = [
  {
    icon: LayoutDashboard,
    title: "Platform analytics",
    description:
      "Monitor platform activity and performance.",
  },
  {
    icon: UsersRound,
    title: "User and project management",
    description:
      "Manage accounts and collaboration projects.",
  },
  {
    icon: Flag,
    title: "Safety and moderation",
    description:
      "Review reports and maintain a safe community.",
  },
];

export default function LoginPage() {
  const { login } = useAuth();

  const [identifier, setIdentifier] =
    useState("");

  const [password, setPassword] =
    useState("");

  const [showPassword, setShowPassword] =
    useState(false);

  const [isSubmitting, setIsSubmitting] =
    useState(false);

  const [error, setError] =
    useState<string | null>(null);

  async function handleSubmit(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    if (isSubmitting) return;

    setError(null);

    if (!identifier.trim() || !password) {
      setError(
        "Enter your email or username and password.",
      );
      return;
    }

    setIsSubmitting(true);

    try {
      await login({
        identifier,
        password,
      });
    } catch (error) {
      setError(
        error instanceof Error
          ? error.message
          : "Unable to sign in. Please try again.",
      );
    } finally {
      setIsSubmitting(false);
    }
  }

  return (
    <main className="min-h-screen bg-surface lg:grid lg:grid-cols-2">
      <section className="relative hidden overflow-hidden bg-heading p-12 text-white lg:flex lg:flex-col xl:p-16">
        <div
          aria-hidden="true"
          className="absolute -right-32 -top-32 h-96 w-96 rounded-full bg-primary/20 blur-3xl"
        />

        <div
          aria-hidden="true"
          className="absolute -bottom-40 -left-32 h-96 w-96 rounded-full bg-primary/15 blur-3xl"
        />

        <div className="relative flex items-center gap-3">
          <div className="rounded-xl bg-primary p-3">
            <Layers3 size={27} />
          </div>

          <div>
            <h1 className="text-2xl font-bold">
              SkillSync
            </h1>

            <p className="text-xs text-slate-400">
              Administration Portal
            </p>
          </div>
        </div>

        <motion.div
          initial={{ opacity: 0, y: 18 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.45 }}
          className="relative my-auto py-16"
        >
          <div className="mb-6 inline-flex items-center gap-2 rounded-full border border-white/15 bg-white/5 px-4 py-2 text-xs text-slate-300">
            <ShieldCheck size={16} />
            Authorized administrators only
          </div>

          <h2 className="max-w-xl text-4xl font-bold leading-tight xl:text-5xl">
            Manage your collaboration platform.
          </h2>

          <p className="mt-5 max-w-lg leading-relaxed text-slate-400">
            Monitor activity, manage users and projects,
            and maintain a productive and safe
            SkillSync community.
          </p>

          <div className="mt-10 space-y-6">
            {features.map((feature, index) => {
              const Icon = feature.icon;

              return (
                <motion.div
                  key={feature.title}
                  initial={{ opacity: 0, x: -12 }}
                  animate={{ opacity: 1, x: 0 }}
                  transition={{
                    duration: 0.3,
                    delay: 0.15 + index * 0.1,
                  }}
                  className="flex items-start gap-4"
                >
                  <div className="rounded-xl bg-white/10 p-3 text-blue-300">
                    <Icon size={22} />
                  </div>

                  <div>
                    <h3 className="font-semibold">
                      {feature.title}
                    </h3>

                    <p className="mt-1 text-sm text-slate-400">
                      {feature.description}
                    </p>
                  </div>
                </motion.div>
              );
            })}
          </div>
        </motion.div>

        <p className="relative text-xs text-slate-500">
          SkillSync â€” Productive Collaboration
          & Partner Finding Platform
        </p>
      </section>

      <section className="flex min-h-screen items-center justify-center px-5 py-12 sm:px-10">
        <motion.div
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.35 }}
          className="w-full max-w-md"
        >
          <div className="mb-8 flex items-center gap-3 lg:hidden">
            <div className="rounded-xl bg-primary p-3 text-white">
              <Layers3 size={26} />
            </div>

            <span className="text-2xl font-bold text-heading">
              SkillSync
            </span>
          </div>

          <div className="mb-7 flex h-14 w-14 items-center justify-center rounded-2xl bg-primary/10 text-primary">
            <LockKeyhole size={27} />
          </div>

          <h2 className="text-3xl font-bold tracking-tight text-heading">
            Administrator login
          </h2>

          <p className="mt-3 text-sm leading-relaxed text-muted">
            Sign in with your authorized SkillSync
            administrator account.
          </p>

          <form
            onSubmit={handleSubmit}
            className="mt-8 space-y-5"
          >
            {error && (
              <div
                role="alert"
                className="flex items-start gap-3 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-danger"
              >
                <AlertCircle
                  size={19}
                  className="mt-0.5 shrink-0"
                />

                <span>{error}</span>
              </div>
            )}

            <div>
              <label
                htmlFor="identifier"
                className="mb-2 block text-sm font-semibold text-heading"
              >
                Email or username
              </label>

              <input
                id="identifier"
                type="text"
                value={identifier}
                onChange={(event) =>
                  setIdentifier(event.target.value)
                }
                autoComplete="username"
                placeholder="Enter email or username"
                required
                maxLength={191}
                disabled={isSubmitting}
                className="w-full rounded-xl border border-divider bg-white px-4 py-3.5 text-sm text-heading outline-none transition focus:border-primary focus:ring-2 focus:ring-primary/15 disabled:opacity-60"
              />
            </div>

            <div>
              <label
                htmlFor="password"
                className="mb-2 block text-sm font-semibold text-heading"
              >
                Password
              </label>

              <div className="relative">
                <input
                  id="password"
                  type={
                    showPassword
                      ? "text"
                      : "password"
                  }
                  value={password}
                  onChange={(event) =>
                    setPassword(event.target.value)
                  }
                  autoComplete="current-password"
                  placeholder="Enter your password"
                  required
                  disabled={isSubmitting}
                  className="w-full rounded-xl border border-divider bg-white py-3.5 pl-4 pr-12 text-sm text-heading outline-none transition focus:border-primary focus:ring-2 focus:ring-primary/15 disabled:opacity-60"
                />

                <button
                  type="button"
                  aria-label={
                    showPassword
                      ? "Hide password"
                      : "Show password"
                  }
                  aria-pressed={showPassword}
                  onClick={() =>
                    setShowPassword(
                      (current) => !current,
                    )
                  }
                  className="absolute inset-y-0 right-0 flex items-center px-4 text-muted hover:text-heading"
                >
                  {showPassword ? (
                    <EyeOff size={19} />
                  ) : (
                    <Eye size={19} />
                  )}
                </button>
              </div>
            </div>

            <button
              type="submit"
              disabled={isSubmitting}
              className="flex w-full items-center justify-center gap-2 rounded-xl bg-primary px-5 py-3.5 text-sm font-semibold text-white shadow-sm transition hover:bg-primary-dark disabled:cursor-not-allowed disabled:opacity-60"
            >
              {isSubmitting ? (
                <>
                  <LoaderCircle
                    size={19}
                    className="animate-spin"
                  />
                  Signing in...
                </>
              ) : (
                <>
                  Sign in to dashboard
                  <ArrowRight size={18} />
                </>
              )}
            </button>
          </form>

          <div className="mt-8 flex items-start gap-3 rounded-xl border border-divider bg-white p-4">
            <ShieldCheck
              size={22}
              className="shrink-0 text-primary"
            />

            <p className="text-xs leading-relaxed text-muted">
              This portal is restricted to verified
              administrator accounts. Access permissions
              are validated by the SkillSync backend.
            </p>
          </div>

          <p className="mt-8 text-center text-xs text-muted">
            Â© {copyrightYear} SkillSync.
            Administration Portal.
          </p>
        </motion.div>
      </section>
    </main>
  );
}
