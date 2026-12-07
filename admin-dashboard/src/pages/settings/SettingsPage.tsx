import {
  ShieldCheck,
  CheckCircle2,
  AlertCircle,
  LogOut,
  RefreshCw,
  LockKeyhole,
} from "lucide-react";

import { useAuth } from "../../hooks/useAuth";

import PageHeader from "../../components/ui/PageHeader";
import UserAvatar from "../../components/ui/UserAvatar";

interface AccountFieldProps {
  label: string;
  value: string;
}

function AccountField({
  label,
  value,
}: AccountFieldProps) {
  return (
    <div className="rounded-xl bg-surface p-4">
      <p className="text-xs font-medium text-muted">
        {label}
      </p>

      <p className="mt-2 break-all text-sm font-semibold text-heading">
        {value}
      </p>
    </div>
  );
}

export default function SettingsPage() {
  const {
    user,
    logout,
    restoreSession,
  } = useAuth();

  return (
    <>
      <PageHeader
        title="Account settings"
        description="View your administrator profile and session information."
      />

      <section className="rounded-2xl border border-divider bg-white p-6 shadow-sm">
        <h2 className="text-lg font-semibold text-heading">
          Administrator profile
        </h2>

        <div className="mt-6 flex flex-wrap items-center gap-4">
          <UserAvatar
            name={user?.fullName ?? "Administrator"}
            imageUrl={user?.profileImageUrl}
            className="h-20 w-20 text-2xl"
          />

          <div className="min-w-0">
            <h3 className="break-words text-xl font-bold text-heading">
              {user?.fullName}
            </h3>

            <p className="mt-1 break-all text-sm text-muted">
              @{user?.username}
            </p>

            <div className="mt-3 inline-flex items-center gap-1.5 rounded-full bg-primary/10 px-3 py-1.5 text-xs font-semibold text-primary">
              <ShieldCheck size={15} />
              Administrator
            </div>
          </div>
        </div>

        <div className="mt-7 grid gap-4 sm:grid-cols-2">
          <AccountField
            label="Full name"
            value={user?.fullName ?? "Unavailable"}
          />

          <AccountField
            label="Username"
            value={user?.username ?? "Unavailable"}
          />

          <AccountField
            label="Email address"
            value={user?.email ?? "Unavailable"}
          />

          <AccountField
            label="Account role"
            value={user?.role ?? "Unavailable"}
          />
        </div>
      </section>

      <section className="mt-6 rounded-2xl border border-divider bg-white p-6 shadow-sm">
        <h2 className="text-lg font-semibold text-heading">
          Account verification
        </h2>

        <div className="mt-5 divide-y divide-divider">
          <div className="flex items-center justify-between gap-3 py-4">
            <span className="text-sm text-heading">
              Email verification
            </span>

            <span className="flex items-center gap-2 text-sm font-medium text-success">
              <CheckCircle2 size={18} />
              Verified
            </span>
          </div>

          <div className="flex items-center justify-between gap-3 py-4">
            <span className="text-sm text-heading">
              Phone verification
            </span>

            {user?.isPhoneVerified === true ? (
              <span className="flex items-center gap-2 text-sm font-medium text-success">
                <CheckCircle2 size={18} />
                Verified
              </span>
            ) : (
              <span className="flex items-center gap-2 text-sm font-medium text-warning">
                <AlertCircle size={18} />
                {user?.isPhoneVerified === false
                  ? "Not verified"
                  : "Unavailable"}
              </span>
            )}
          </div>
        </div>
      </section>

      <section className="mt-6 rounded-2xl border border-divider bg-white p-6 shadow-sm">
        <div className="flex items-start gap-4">
          <div className="rounded-xl bg-primary/10 p-3 text-primary">
            <LockKeyhole size={23} />
          </div>

          <div>
            <h2 className="text-lg font-semibold text-heading">
              Session and security
            </h2>

            <p className="mt-2 text-sm leading-relaxed text-muted">
              Administrator permissions are validated by
              the backend. You can revalidate your current
              session or sign out of the workspace.
            </p>
          </div>
        </div>

        <div className="mt-6 flex flex-wrap gap-3">
          <button
            type="button"
            onClick={() => void restoreSession()}
            className="flex items-center gap-2 rounded-xl border border-divider px-4 py-3 text-sm font-medium text-heading transition hover:bg-surface"
          >
            <RefreshCw size={17} />
            Verify session
          </button>

          <button
            type="button"
            onClick={logout}
            className="flex items-center gap-2 rounded-xl border border-red-200 px-4 py-3 text-sm font-medium text-danger transition hover:bg-red-50"
          >
            <LogOut size={17} />
            Sign out
          </button>
        </div>
      </section>
    </>
  );
}