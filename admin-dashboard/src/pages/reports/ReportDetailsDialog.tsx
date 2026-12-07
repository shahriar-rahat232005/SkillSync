import {
  useCallback,
  useState,
} from "react";

import {
  Flag,
  UserRound,
  FolderKanban,
  Search,
  CheckCircle2,
  XCircle,
  RefreshCw,
  ShieldCheck,
  Eye,
  AlertCircle,
} from "lucide-react";

import { useAuth } from "../../hooks/useAuth";
import { useApiQuery } from "../../hooks/useApiQuery";

import { reportsService } from "../../services/reports.service";

import {
  REPORT_REASONS,
  REPORT_STATUSES,
  type ReviewStatus,
  type ReportUser,
} from "../../types/reports";

import { formatDateTime } from "../../utils/formatters";

import Modal from "../../components/ui/Modal";
import PageLoader from "../../components/ui/PageLoader";
import ErrorState from "../../components/ui/ErrorState";
import UserAvatar from "../../components/ui/UserAvatar";
import ReportStatusBadge from "../../components/ui/ReportStatusBadge";

import ReportReviewDialog from "./ReportReviewDialog";

import UserDetailsDialog from "../users/UserDetailsDialog";
import ProjectDetailsDialog from "../projects/ProjectDetailsDialog";

interface ReportDetailsDialogProps {
  reportId: string;
  onClose: () => void;
  onUpdated: () => void;
}

interface UserInformationProps {
  label: string;
  user: ReportUser | null;
}

function UserInformation({
  label,
  user,
}: UserInformationProps) {
  return (
    <div className="rounded-xl border border-divider p-4">
      <p className="mb-3 text-xs font-medium text-muted">
        {label}
      </p>

      {user ? (
        <div className="flex items-center gap-3">
          <UserAvatar
            name={user.fullName}
            imageUrl={user.profileImageUrl ?? null}
            className="h-10 w-10 text-sm"
          />

          <div className="min-w-0">
            <p className="break-words text-sm font-semibold text-heading">
              {user.fullName}
            </p>

            <p className="break-all text-xs text-muted">
              @{user.username}
            </p>
          </div>
        </div>
      ) : (
        <p className="text-sm text-muted">
          Account unavailable or removed.
        </p>
      )}
    </div>
  );
}

export default function ReportDetailsDialog({
  reportId,
  onClose,
  onUpdated,
}: ReportDetailsDialogProps) {
  const { user: administrator } = useAuth();

  const [reviewAction, setReviewAction] =
    useState<ReviewStatus | null>(null);

  const [selectedUserId, setSelectedUserId] =
    useState<string | null>(null);

  const [selectedProjectId, setSelectedProjectId] =
    useState<string | null>(null);

  const [notice, setNotice] =
    useState<string | null>(null);

  const query = useCallback(
    (signal: AbortSignal) =>
      reportsService.getReport(reportId, signal),
    [reportId],
  );

  const {
    data,
    error,
    isLoading,
    isRefreshing,
    refresh,
  } = useApiQuery(query);

  const finalized =
    data?.status === "RESOLVED" ||
    data?.status === "DISMISSED";

  const ownReport =
    data != null &&
    data.reporterId === administrator?.id;

  const canReview =
    data != null &&
    !finalized &&
    !ownReport &&
    !error &&
    !isLoading &&
    !isRefreshing;

  const nestedDialogOpen =
    reviewAction !== null ||
    selectedUserId !== null ||
    selectedProjectId !== null;

  async function handleReview(note: string) {
    if (!reviewAction || !canReview) {
      throw new Error(
        "This report cannot currently be reviewed.",
      );
    }

    const updated = await reportsService.reviewReport(
      reportId,
      reviewAction,
      note,
    );

    setNotice(
      `Report status updated to ${REPORT_STATUSES[updated.status]}.`,
    );

    setReviewAction(null);

    refresh();
    onUpdated();
  }

  function handleTargetUpdated() {
    refresh();
    onUpdated();
  }

  return (
    <>
      <Modal
        title="Report details"
        description="Investigate the submitted report and manage its review status."
        onClose={onClose}
        busy={nestedDialogOpen}
        wide
      >
        {isLoading && !data && (
          <PageLoader message="Loading report details..." />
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
            Unable to refresh report details.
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
            <div className="flex items-start gap-4 rounded-xl border border-divider bg-surface p-4">
              <div className="rounded-xl bg-primary/10 p-3 text-primary">
                <Flag size={25} />
              </div>

              <div className="min-w-0 flex-1">
                <h3 className="break-words text-xl font-bold text-heading">
                  {data.targetLabel}
                </h3>

                <p className="mt-1 text-sm text-muted">
                  {REPORT_REASONS[data.reason]}
                </p>

                <div className="mt-3 flex flex-wrap items-center gap-2">
                  <ReportStatusBadge
                    status={data.status}
                  />

                  <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs font-medium text-slate-600">
                    {data.targetType === "USER"
                      ? "User report"
                      : "Project report"}
                  </span>
                </div>
              </div>

              <button
                type="button"
                aria-label="Refresh report details"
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
              Report information
            </h3>

            <dl className="grid gap-4 rounded-xl border border-divider p-4 sm:grid-cols-2">
              {[
                {
                  label: "Report ID",
                  value: data.id,
                },
                {
                  label: "Target ID",
                  value: data.targetId,
                },
                {
                  label: "Reason",
                  value: REPORT_REASONS[data.reason],
                },
                {
                  label: "Target type",
                  value: data.targetType,
                },
                {
                  label: "Submitted",
                  value: formatDateTime(data.createdAt),
                },
                {
                  label: "Last updated",
                  value: formatDateTime(data.updatedAt),
                },
              ].map((item) => (
                <div key={item.label}>
                  <dt className="text-xs text-muted">
                    {item.label}
                  </dt>

                  <dd className="mt-1 break-all text-sm font-medium text-heading">
                    {item.value}
                  </dd>
                </div>
              ))}
            </dl>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Report description
            </h3>

            <div className="whitespace-pre-wrap break-words rounded-xl border border-divider p-4 text-sm leading-relaxed text-heading">
              {data.description ||
                "The reporter did not provide an additional description."}
            </div>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Reporter
            </h3>

            <UserInformation
              label="Submitted by"
              user={data.reporter}
            />

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Reported target
            </h3>

            {data.targetType === "USER" ? (
              data.reportedUser ? (
                <div className="rounded-xl border border-divider p-4">
                  <div className="flex flex-wrap items-center gap-3">
                    <UserAvatar
                      name={data.reportedUser.fullName}
                      imageUrl={
                        data.reportedUser.profileImageUrl ?? null
                      }
                      className="h-12 w-12"
                    />

                    <div className="min-w-0 flex-1">
                      <p className="break-words font-semibold text-heading">
                        {data.reportedUser.fullName}
                      </p>

                      <p className="break-all text-sm text-muted">
                        @{data.reportedUser.username}
                      </p>

                      <div className="mt-2 flex flex-wrap gap-2">
                        <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs text-slate-600">
                          {data.reportedUser.role}
                        </span>

                        <span
                          className={`rounded-full px-2.5 py-1 text-xs font-medium ${
                            data.reportedUser.isSuspended
                              ? "bg-red-50 text-red-700"
                              : "bg-green-50 text-green-700"
                          }`}
                        >
                          {data.reportedUser.isSuspended
                            ? "Suspended"
                            : "Active"}
                        </span>
                      </div>
                    </div>
                  </div>

                  <button
                    type="button"
                    disabled={isRefreshing || !!error}
                    onClick={() =>
                      setSelectedUserId(
                        data.reportedUser!.id,
                      )
                    }
                    className="mt-4 flex items-center gap-2 rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-primary hover:bg-primary/5 disabled:opacity-50"
                  >
                    <UserRound size={17} />
                    Inspect user account
                  </button>
                </div>
              ) : (
                <div className="rounded-xl bg-surface p-4 text-sm text-muted">
                  The reported user account is no longer
                  available. The report record has been preserved.
                </div>
              )
            ) : data.reportedProject ? (
              <div className="rounded-xl border border-divider p-4">
                <div className="flex items-start gap-3">
                  <div className="rounded-xl bg-primary/10 p-3 text-primary">
                    <FolderKanban size={23} />
                  </div>

                  <div className="min-w-0 flex-1">
                    <p className="break-words font-semibold text-heading">
                      {data.reportedProject.title}
                    </p>

                    <p className="mt-1 text-xs text-muted">
                      {data.reportedProject.category.replaceAll("_", " ")}
                    </p>

                    <p className="mt-1 text-xs text-muted">
                      Owner:{" "}
                      {data.reportedProject.owner.fullName}
                    </p>

                    <div className="mt-3 flex flex-wrap gap-2">
                      <span className="rounded-full bg-slate-100 px-2.5 py-1 text-xs text-slate-600">
                        {data.reportedProject.status.replaceAll("_", " ")}
                      </span>

                      <span
                        className={`rounded-full px-2.5 py-1 text-xs font-medium ${
                          data.reportedProject.isHidden
                            ? "bg-red-50 text-red-700"
                            : "bg-green-50 text-green-700"
                        }`}
                      >
                        {data.reportedProject.isHidden
                          ? "Hidden"
                          : "Visible"}
                      </span>
                    </div>
                  </div>
                </div>

                <div className="mt-4 flex flex-wrap gap-2">
                  <button
                    type="button"
                    disabled={isRefreshing || !!error}
                    onClick={() =>
                      setSelectedProjectId(
                        data.reportedProject!.id,
                      )
                    }
                    className="flex items-center gap-2 rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-primary hover:bg-primary/5 disabled:opacity-50"
                  >
                    <Eye size={17} />
                    Inspect project
                  </button>

                  <button
                    type="button"
                    disabled={isRefreshing || !!error}
                    onClick={() =>
                      setSelectedUserId(
                        data.reportedProject!.owner.id,
                      )
                    }
                    className="flex items-center gap-2 rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-primary hover:bg-primary/5 disabled:opacity-50"
                  >
                    <UserRound size={17} />
                    Inspect owner
                  </button>
                </div>
              </div>
            ) : (
              <div className="rounded-xl bg-surface p-4 text-sm text-muted">
                The reported project is no longer available.
                The report record has been preserved.
              </div>
            )}

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Administrator investigation
            </h3>

            <section className="rounded-xl border border-divider p-4">
              <div className="flex items-center gap-2">
                <ShieldCheck
                  size={20}
                  className="text-primary"
                />

                <p className="font-semibold text-heading">
                  Review information
                </p>
              </div>

              <dl className="mt-4 grid gap-4 sm:grid-cols-2">
                <div>
                  <dt className="text-xs text-muted">
                    Reviewed by
                  </dt>

                  <dd className="mt-1 text-sm font-medium text-heading">
                    {data.reviewedBy
                      ? `${data.reviewedBy.fullName} (@${data.reviewedBy.username})`
                      : "Not available"}
                  </dd>
                </div>

                <div>
                  <dt className="text-xs text-muted">
                    Review started
                  </dt>

                  <dd className="mt-1 text-sm text-heading">
                    {data.reviewedAt
                      ? formatDateTime(data.reviewedAt)
                      : "Not reviewed"}
                  </dd>
                </div>

                <div>
                  <dt className="text-xs text-muted">
                    Finalized at
                  </dt>

                  <dd className="mt-1 text-sm text-heading">
                    {data.resolvedAt
                      ? formatDateTime(data.resolvedAt)
                      : "Not finalized"}
                  </dd>
                </div>
              </dl>

              <div className="mt-4 border-t border-divider pt-4">
                <p className="text-xs font-medium text-muted">
                  Internal administrator note
                </p>

                <p className="mt-2 whitespace-pre-wrap break-words text-sm leading-relaxed text-heading">
                  {data.reviewNote ||
                    "No review note has been recorded."}
                </p>
              </div>
            </section>

            {finalized && (
              <div className="mt-4 flex items-start gap-2 rounded-xl bg-surface p-3 text-sm text-muted">
                <CheckCircle2
                  size={18}
                  className="shrink-0"
                />

                This report has been finalized.
                Further report status changes are unavailable.
              </div>
            )}

            {ownReport && !finalized && (
              <div className="mt-4 flex items-start gap-2 rounded-xl bg-amber-50 p-3 text-sm text-amber-800">
                <AlertCircle
                  size={18}
                  className="shrink-0"
                />

                Administrators cannot review reports
                that they submitted themselves.
              </div>
            )}

            {!finalized && !ownReport && (
              <div className="mt-4 rounded-xl bg-blue-50 p-3 text-sm leading-relaxed text-blue-800">
                Report review and target moderation are separate
                operations. Inspect the reported target and take
                any necessary moderation action before finalizing
                the report.
              </div>
            )}

            <div className="mt-6 flex flex-wrap justify-end gap-2">
              <button
                type="button"
                onClick={onClose}
                className="rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-heading hover:bg-surface"
              >
                Close
              </button>

              {!finalized && !ownReport && (
                <>
                  {data.status === "PENDING" && (
                    <button
                      type="button"
                      disabled={!canReview}
                      onClick={() =>
                        setReviewAction("UNDER_REVIEW")
                      }
                      className="flex items-center gap-2 rounded-xl bg-blue-600 px-4 py-2.5 text-sm font-semibold text-white hover:bg-blue-700 disabled:opacity-50"
                    >
                      <Search size={17} />
                      Start review
                    </button>
                  )}

                  <button
                    type="button"
                    disabled={!canReview}
                    onClick={() =>
                      setReviewAction("RESOLVED")
                    }
                    className="flex items-center gap-2 rounded-xl bg-green-600 px-4 py-2.5 text-sm font-semibold text-white hover:bg-green-700 disabled:opacity-50"
                  >
                    <CheckCircle2 size={17} />
                    Resolve
                  </button>

                  <button
                    type="button"
                    disabled={!canReview}
                    onClick={() =>
                      setReviewAction("DISMISSED")
                    }
                    className="flex items-center gap-2 rounded-xl border border-divider px-4 py-2.5 text-sm font-semibold text-heading hover:bg-surface disabled:opacity-50"
                  >
                    <XCircle size={17} />
                    Dismiss
                  </button>
                </>
              )}
            </div>
          </>
        )}
      </Modal>

      {reviewAction && data && (
        <ReportReviewDialog
          key={reviewAction}
          targetLabel={data.targetLabel}
          status={reviewAction}
          onConfirm={handleReview}
          onClose={() => setReviewAction(null)}
        />
      )}

      {selectedUserId && (
        <UserDetailsDialog
          key={selectedUserId}
          userId={selectedUserId}
          onClose={() => {
            setSelectedUserId(null);
            refresh();
          }}
          onUpdated={handleTargetUpdated}
        />
      )}

      {selectedProjectId && (
        <ProjectDetailsDialog
          key={selectedProjectId}
          projectId={selectedProjectId}
          onClose={() => {
            setSelectedProjectId(null);
            refresh();
          }}
          onUpdated={handleTargetUpdated}
        />
      )}
    </>
  );
}