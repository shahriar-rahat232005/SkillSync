import {
  useCallback,
  useState,
} from "react";

import {
  ShieldCheck,
  ShieldAlert,
  ShieldOff,
  Mail,
  CalendarDays,
  FolderKanban,
  MessageCircle,
  Star,
  UserRoundPlus,
  CheckCircle2,
  RefreshCw,
} from "lucide-react";

import { useAuth } from "../../hooks/useAuth";
import { useApiQuery } from "../../hooks/useApiQuery";

import { usersService } from "../../services/users.service";

import {
  formatDateTime,
  formatNumber,
} from "../../utils/formatters";

import Modal from "../../components/ui/Modal";
import ModerationDialog from "../../components/ui/ModerationDialog";
import UserAvatar from "../../components/ui/UserAvatar";
import StatusBadge from "../../components/ui/StatusBadge";
import PageLoader from "../../components/ui/PageLoader";
import ErrorState from "../../components/ui/ErrorState";

interface UserDetailsDialogProps {
  userId: string;
  onClose: () => void;
  onUpdated: () => void;
}

export default function UserDetailsDialog({
  userId,
  onClose,
  onUpdated,
}: UserDetailsDialogProps) {
  const { user: administrator } = useAuth();

  const [moderating, setModerating] =
    useState(false);

  const [notice, setNotice] =
    useState<string | null>(null);

  const query = useCallback(
    (signal: AbortSignal) =>
      usersService.getUserDetails(
        userId,
        signal,
      ),
    [userId],
  );

  const {
    data,
    error,
    isLoading,
    isRefreshing,
    refresh,
  } = useApiQuery(query);

  const canModerate =
    data !== null &&
    !error &&
    !isRefreshing &&
    data.user.role !== "ADMIN" &&
    data.user.id !== administrator?.id;

  async function handleModeration(
    reason: string,
  ) {
    if (!data || !canModerate) {
      throw new Error(
        "The account cannot currently be moderated.",
      );
    }

    const suspend =
      !data.suspension.isSuspended;

    await usersService.updateSuspension(
      userId,
      suspend,
      reason,
    );

    setNotice(
      suspend
        ? "User account suspended successfully."
        : "User account restored successfully.",
    );

    setModerating(false);

    refresh();
    onUpdated();
  }

  return (
    <>
      <Modal
        title="User account details"
        description="View account information, activity and moderation status."
        onClose={onClose}
        busy={moderating}
        wide
      >
        {isLoading && !data && (
          <PageLoader message="Loading user details..." />
        )}

        {error && !data && (
          <ErrorState
            message={error}
            onRetry={refresh}
          />
        )}

        {error && data && (
          <div
            role="alert"
            className="mb-4 rounded-xl bg-amber-50 p-3 text-sm text-amber-800"
          >
            Unable to refresh account details.
            {" "}{error}
          </div>
        )}

        {notice && (
          <div
            role="status"
            className="mb-4 flex items-center gap-2 rounded-xl bg-green-50 p-3 text-sm text-green-700"
          >
            <CheckCircle2 size={18} />
            {notice}
          </div>
        )}

        {data && (
          <>
            <div className="flex flex-wrap items-center gap-4 rounded-xl border border-divider bg-surface p-4">
              <UserAvatar
                name={data.user.fullName}
                imageUrl={data.user.profileImageUrl}
                className="h-16 w-16 text-xl"
              />

              <div className="min-w-0 flex-1">
                <h3 className="break-words text-xl font-bold text-heading">
                  {data.user.fullName}
                </h3>

                <p className="mt-1 break-all text-sm text-muted">
                  @{data.user.username}
                </p>

                <div className="mt-3 flex flex-wrap gap-2">
                  <StatusBadge
                    status={data.user.role}
                  />

                  <StatusBadge
                    status={
                      data.suspension.isSuspended
                        ? "SUSPENDED"
                        : "ACTIVE"
                    }
                  />
                </div>
              </div>

              <button
                type="button"
                aria-label="Refresh user details"
                disabled={isRefreshing}
                onClick={refresh}
                className="rounded-lg border border-divider bg-white p-2 text-muted hover:text-primary disabled:opacity-50"
              >
                <RefreshCw
                  size={18}
                  className={
                    isRefreshing
                      ? "animate-spin"
                      : ""
                  }
                />
              </button>
            </div>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Account information
            </h3>

            <dl className="grid gap-4 rounded-xl border border-divider p-4 sm:grid-cols-2">
              <div>
                <dt className="flex items-center gap-2 text-xs text-muted">
                  <Mail size={15} />
                  Email address
                </dt>

                <dd className="mt-1 break-all text-sm font-medium text-heading">
                  {data.user.email}
                </dd>
              </div>

              <div>
                <dt className="text-xs text-muted">
                  Email verification
                </dt>

                <dd className="mt-2">
                  <StatusBadge
                    status={
                      data.user.isEmailVerified
                        ? "VERIFIED"
                        : "UNVERIFIED"
                    }
                  />
                </dd>
              </div>

              <div>
                <dt className="text-xs text-muted">
                  Phone verification
                </dt>

                <dd className="mt-2">
                  <StatusBadge
                    status={
                      data.user.isPhoneVerified
                        ? "VERIFIED"
                        : "UNVERIFIED"
                    }
                  />
                </dd>
              </div>

              <div>
                <dt className="flex items-center gap-2 text-xs text-muted">
                  <CalendarDays size={15} />
                  Registered
                </dt>

                <dd className="mt-1 text-sm font-medium text-heading">
                  {formatDateTime(
                    data.user.createdAt,
                  )}
                </dd>
              </div>

              <div>
                <dt className="text-xs text-muted">
                  Last updated
                </dt>

                <dd className="mt-1 text-sm font-medium text-heading">
                  {formatDateTime(
                    data.user.updatedAt,
                  )}
                </dd>
              </div>

              <div>
                <dt className="text-xs text-muted">
                  Account ID
                </dt>

                <dd className="mt-1 break-all font-mono text-xs text-heading">
                  {data.user.id}
                </dd>
              </div>
            </dl>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Platform activity
            </h3>

            <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
              {[
                {
                  label: "Owned projects",
                  value: data.user._count.ownedProjects,
                  icon: FolderKanban,
                },
                {
                  label: "Join requests",
                  value: data.user._count.joinRequests,
                  icon: UserRoundPlus,
                },
                {
                  label: "Comments",
                  value: data.user._count.comments,
                  icon: MessageCircle,
                },
                {
                  label: "Ratings received",
                  value: data.user._count.ratingsReceived,
                  icon: Star,
                },
              ].map((item) => {
                const Icon = item.icon;

                return (
                  <div
                    key={item.label}
                    className="rounded-xl border border-divider p-3"
                  >
                    <Icon
                      size={19}
                      className="text-primary"
                    />

                    <p className="mt-2 text-xl font-bold text-heading">
                      {formatNumber(item.value)}
                    </p>

                    <p className="mt-1 text-xs text-muted">
                      {item.label}
                    </p>
                  </div>
                );
              })}
            </div>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Account moderation
            </h3>

            <section
              className={`rounded-xl border p-4 ${
                data.suspension.isSuspended
                  ? "border-red-200 bg-red-50"
                  : "border-green-200 bg-green-50"
              }`}
            >
              <div className="flex items-center gap-2">
                {data.suspension.isSuspended ? (
                  <ShieldAlert
                    size={21}
                    className="text-red-600"
                  />
                ) : (
                  <ShieldCheck
                    size={21}
                    className="text-green-600"
                  />
                )}

                <p className="font-semibold text-heading">
                  {data.suspension.isSuspended
                    ? "Account suspended"
                    : "Account active"}
                </p>
              </div>

              {data.suspension.isSuspended ? (
                <>
                  <p className="mt-3 text-xs font-medium text-muted">
                    Suspension reason
                  </p>

                  <p className="mt-1 whitespace-pre-wrap break-words text-sm text-heading">
                    {data.suspension.suspensionReason ||
                      "No reason available"}
                  </p>

                  <p className="mt-3 text-xs text-muted">
                    Suspended at:{" "}
                    {formatDateTime(
                      data.suspension.suspendedAt,
                    )}
                  </p>
                </>
              ) : (
                <p className="mt-2 text-sm text-muted">
                  This account is not currently suspended.
                  Other authentication requirements still apply.
                </p>
              )}
            </section>

            {!canModerate &&
              data.user.role === "ADMIN" && (
                <p className="mt-3 text-xs text-muted">
                  Administrator accounts are protected
                  from suspension.
                </p>
              )}

            <div className="mt-6 flex flex-wrap justify-end gap-3">
              <button
                type="button"
                onClick={onClose}
                className="rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-heading hover:bg-surface"
              >
                Close
              </button>

              {data.user.role !== "ADMIN" &&
                data.user.id !== administrator?.id && (
                  <button
                    type="button"
                    disabled={!canModerate}
                    onClick={() => {
                      setNotice(null);
                      setModerating(true);
                    }}
                    className={`flex items-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-50 ${
                      data.suspension.isSuspended
                        ? "bg-green-600 hover:bg-green-700"
                        : "bg-red-600 hover:bg-red-700"
                    }`}
                  >
                    {data.suspension.isSuspended ? (
                      <ShieldCheck size={18} />
                    ) : (
                      <ShieldOff size={18} />
                    )}

                    {data.suspension.isSuspended
                      ? "Restore account"
                      : "Suspend account"}
                  </button>
                )}
            </div>
          </>
        )}
      </Modal>

      {moderating && data && (
        <ModerationDialog
          title={
            data.suspension.isSuspended
              ? "Restore user account"
              : "Suspend user account"
          }
          targetName={data.user.fullName}
          description={
            data.suspension.isSuspended
              ? "This will remove the account suspension and allow the user to authenticate again, subject to existing verification requirements."
              : "This will prevent the user from signing in and accessing protected platform operations. Active socket connections will be disconnected. Existing account data will be preserved."
          }
          actionLabel={
            data.suspension.isSuspended
              ? "Restore account"
              : "Suspend account"
          }
          destructive={
            !data.suspension.isSuspended
          }
          onConfirm={handleModeration}
          onClose={() =>
            setModerating(false)
          }
        />
      )}
    </>
  );
}