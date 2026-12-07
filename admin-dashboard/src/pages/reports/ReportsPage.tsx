import {
  useCallback,
  useState,
} from "react";

import type { FormEvent } from "react";

import {
  Flag,
  Clock3,
  Search,
  CheckCircle2,
  XCircle,
  ShieldBan,
  FilterX,
  Eye,
  History,
  AlertCircle,
  LoaderCircle,
  UserRound,
  FolderKanban,
} from "lucide-react";

import { useApiQuery } from "../../hooks/useApiQuery";

import { reportsService } from "../../services/reports.service";

import {
  REPORT_REASONS,
  REPORT_STATUSES,
  type ReportReason,
  type ReportStatus,
  type ReportTargetType,
} from "../../types/reports";

import type { SortOrder } from "../../types/users";

import {
  formatDate,
  formatNumber,
} from "../../utils/formatters";

import PageHeader from "../../components/ui/PageHeader";
import PageLoader from "../../components/ui/PageLoader";
import ErrorState from "../../components/ui/ErrorState";
import EmptyState from "../../components/ui/EmptyState";
import RefreshButton from "../../components/ui/RefreshButton";
import Pagination from "../../components/ui/Pagination";
import ReportStatusBadge from "../../components/ui/ReportStatusBadge";

import ReportDetailsDialog from "./ReportDetailsDialog";
import ModerationLogsPanel from "./ModerationLogsPanel";

type ActiveTab = "reports" | "history";

const selectStyle =
  "w-full rounded-xl border border-divider bg-white px-3 py-2.5 text-sm text-heading outline-none focus:border-primary focus:ring-2 focus:ring-primary/10";

function ReportsPanel() {
  const [searchInput, setSearchInput] =
    useState("");

  const [search, setSearch] =
    useState("");

  const [status, setStatus] =
    useState<ReportStatus | "">("");

  const [targetType, setTargetType] =
    useState<ReportTargetType | "">("");

  const [reason, setReason] =
    useState<ReportReason | "">("");

  const [sort, setSort] =
    useState<SortOrder>("newest");

  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(10);

  const [selectedReportId, setSelectedReportId] =
    useState<string | null>(null);

  const summaryQuery = useCallback(
    (signal: AbortSignal) =>
      reportsService.getSummary(signal),
    [],
  );

  const listQuery = useCallback(
    (signal: AbortSignal) =>
      reportsService.getReports(
        {
          page,
          limit,
          sort,
          search: search || undefined,
          status: status || undefined,
          targetType: targetType || undefined,
          reason: reason || undefined,
        },
        signal,
      ),
    [
      page,
      limit,
      sort,
      search,
      status,
      targetType,
      reason,
    ],
  );

  const summary = useApiQuery(summaryQuery);
  const reports = useApiQuery(listQuery);

  const busy =
    reports.isLoading ||
    reports.isRefreshing;

  const hasFilters =
    search !== "" ||
    status !== "" ||
    targetType !== "" ||
    reason !== "" ||
    sort !== "newest";

  function refreshAll() {
    summary.refresh();
    reports.refresh();
  }

  function handleSearch(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    const nextSearch = searchInput.trim();

    if (nextSearch === search && page === 1) {
      reports.refresh();
      return;
    }

    setSearch(nextSearch);
    setPage(1);
  }

  function clearFilters() {
    setSearchInput("");
    setSearch("");
    setStatus("");
    setTargetType("");
    setReason("");
    setSort("newest");
    setPage(1);
  }

  const summaryCards = [
    {
      label: "Total reports",
      value: summary.data?.totalReports,
      icon: Flag,
      color: "bg-primary/10 text-primary",
      filter: "",
    },
    {
      label: "Pending",
      value: summary.data?.pendingReports,
      icon: Clock3,
      color: "bg-amber-50 text-amber-700",
      filter: "PENDING",
    },
    {
      label: "Under review",
      value: summary.data?.underReviewReports,
      icon: Search,
      color: "bg-blue-50 text-blue-700",
      filter: "UNDER_REVIEW",
    },
    {
      label: "Resolved",
      value: summary.data?.resolvedReports,
      icon: CheckCircle2,
      color: "bg-green-50 text-green-700",
      filter: "RESOLVED",
    },
    {
      label: "Dismissed",
      value: summary.data?.dismissedReports,
      icon: XCircle,
      color: "bg-slate-100 text-slate-600",
      filter: "DISMISSED",
    },
    {
      label: "User blocks",
      value: summary.data?.totalBlocks,
      icon: ShieldBan,
      color: "bg-red-50 text-red-700",
      filter: null,
    },
  ] as const;

  return (
    <>
      <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="font-semibold text-heading">
            Safety overview
          </h2>

          <p className="mt-1 text-xs text-muted">
            Platform-wide report and blocking statistics.
          </p>
        </div>

        <RefreshButton
          onClick={refreshAll}
          loading={
            busy ||
            summary.isLoading ||
            summary.isRefreshing
          }
        />
      </div>

      {summary.error && (
        <div
          role="alert"
          className="mb-4 flex items-start gap-2 rounded-xl bg-amber-50 p-3 text-sm text-amber-800"
        >
          <AlertCircle
            size={18}
            className="shrink-0"
          />

          <div className="flex-1">
            Unable to refresh report statistics.
            {" "}{summary.error}
          </div>

          <button
            type="button"
            onClick={summary.refresh}
            className="font-medium underline"
          >
            Retry
          </button>
        </div>
      )}

      <div className="mb-6 grid grid-cols-2 gap-3 lg:grid-cols-3 2xl:grid-cols-6">
        {summaryCards.map((item) => {
          const Icon = item.icon;
          const filter = item.filter;

          const content = (
            <>
              <div
                className={`inline-flex rounded-xl p-2.5 ${item.color}`}
              >
                <Icon size={21} />
              </div>

              <p className="mt-3 text-xs font-medium text-muted">
                {item.label}
              </p>

              <p className="mt-1 text-2xl font-bold text-heading">
                {item.value === undefined
                  ? "—"
                  : formatNumber(item.value)}
              </p>
            </>
          );

          const baseStyle =
            "rounded-2xl border border-divider bg-white p-4 text-left shadow-sm";

          if (filter === null) {
            return (
              <div
                key={item.label}
                className={baseStyle}
              >
                {content}
              </div>
            );
          }

          return (
            <button
              key={item.label}
              type="button"
              aria-pressed={status === filter}
              onClick={() => {
                clearFilters();
                setStatus(filter);
              }}
              className={`${baseStyle} transition hover:border-primary/40 ${
                status === filter
                  ? "ring-1 ring-primary/30"
                  : ""
              }`}
            >
              {content}
            </button>
          );
        })}
      </div>

      <section className="mb-5 rounded-2xl border border-divider bg-white p-5 shadow-sm">
        <div className="flex items-center justify-between gap-3">
          <div>
            <h2 className="font-semibold text-heading">
              Report filters
            </h2>

            <p className="mt-1 text-xs text-muted">
              {reports.data
                ? `${formatNumber(reports.data.pagination.total)} matching reports`
                : "Search and investigate submitted reports"}
            </p>
          </div>
        </div>

        <form
          onSubmit={handleSearch}
          className="mt-5 flex flex-col gap-3 sm:flex-row"
        >
          <div className="relative min-w-0 flex-1">
            <Search
              size={19}
              className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-muted"
            />

            <input
              type="search"
              aria-label="Search reports"
              value={searchInput}
              maxLength={191}
              onChange={(event) =>
                setSearchInput(event.target.value)
              }
              placeholder="Search report ID, target, reporter or description..."
              className="w-full rounded-xl border border-divider bg-white py-2.5 pl-10 pr-4 text-sm text-heading outline-none focus:border-primary focus:ring-2 focus:ring-primary/10"
            />
          </div>

          <button
            type="submit"
            disabled={busy}
            className="flex items-center justify-center gap-2 rounded-xl bg-primary px-5 py-2.5 text-sm font-semibold text-white hover:bg-primary-dark disabled:opacity-50"
          >
            <Search size={17} />
            Search
          </button>
        </form>

        <div className="mt-4 grid gap-3 sm:grid-cols-2 xl:grid-cols-5">
          <div>
            <label
              htmlFor="report-status"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Report status
            </label>

            <select
              id="report-status"
              value={status}
              onChange={(event) => {
                setStatus(
                  event.target.value as ReportStatus | "",
                );

                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="">
                All statuses
              </option>

              {Object.entries(REPORT_STATUSES).map(
                ([value, label]) => (
                  <option
                    key={value}
                    value={value}
                  >
                    {label}
                  </option>
                ),
              )}
            </select>
          </div>

          <div>
            <label
              htmlFor="report-target"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Target type
            </label>

            <select
              id="report-target"
              value={targetType}
              onChange={(event) => {
                setTargetType(
                  event.target.value as ReportTargetType | "",
                );

                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="">
                All targets
              </option>

              <option value="USER">
                User reports
              </option>

              <option value="PROJECT">
                Project reports
              </option>
            </select>
          </div>

          <div>
            <label
              htmlFor="report-reason"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Report reason
            </label>

            <select
              id="report-reason"
              value={reason}
              onChange={(event) => {
                setReason(
                  event.target.value as ReportReason | "",
                );

                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="">
                All reasons
              </option>

              {Object.entries(REPORT_REASONS).map(
                ([value, label]) => (
                  <option
                    key={value}
                    value={value}
                  >
                    {label}
                  </option>
                ),
              )}
            </select>
          </div>

          <div>
            <label
              htmlFor="report-sort"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Sort order
            </label>

            <select
              id="report-sort"
              value={sort}
              onChange={(event) => {
                setSort(
                  event.target.value as SortOrder,
                );

                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="newest">
                Newest first
              </option>

              <option value="oldest">
                Oldest first
              </option>
            </select>
          </div>

          <div className="flex items-end">
            <button
              type="button"
              disabled={
                !hasFilters &&
                searchInput.length === 0
              }
              onClick={clearFilters}
              className="flex w-full items-center justify-center gap-2 rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-muted hover:border-primary hover:text-primary disabled:cursor-not-allowed disabled:opacity-40"
            >
              <FilterX size={17} />
              Clear filters
            </button>
          </div>
        </div>
      </section>

      {reports.isLoading && !reports.data && (
        <PageLoader message="Loading submitted reports..." />
      )}

      {reports.error && !reports.data && (
        <ErrorState
          message={reports.error}
          onRetry={reports.refresh}
        />
      )}

      {reports.error && reports.data && (
        <div
          role="alert"
          className="mb-5 flex items-start gap-2 rounded-xl bg-amber-50 p-4 text-sm text-amber-800"
        >
          <AlertCircle
            size={19}
            className="shrink-0"
          />

          <p>
            Unable to refresh the report list.
            Previously loaded records are displayed.
            {" "}{reports.error}
          </p>
        </div>
      )}

      {reports.data && (
        <section
          aria-busy={busy}
          className="min-w-0 overflow-hidden rounded-2xl border border-divider bg-white shadow-sm"
        >
          <div className="flex items-center justify-between gap-3 border-b border-divider p-5">
            <div>
              <h2 className="font-semibold text-heading">
                Submitted reports
              </h2>

              <p className="mt-1 text-xs text-muted">
                Inspect reports and manage investigation outcomes.
              </p>
            </div>

            {reports.isRefreshing && (
              <div
                role="status"
                className="flex items-center gap-2 text-xs text-primary"
              >
                <LoaderCircle
                  size={16}
                  className="animate-spin"
                />

                Updating...
              </div>
            )}
          </div>

          {reports.data.reports.length === 0 ? (
            <div className="p-6">
              <EmptyState
                icon={Flag}
                title="No reports found"
                description={
                  hasFilters
                    ? "Try a different search or clear the selected filters."
                    : "Submitted user and project reports will appear here."
                }
              />

              {hasFilters && (
                <div className="mt-4 text-center">
                  <button
                    type="button"
                    onClick={clearFilters}
                    className="rounded-lg border border-divider px-4 py-2 text-sm font-medium text-primary hover:bg-surface"
                  >
                    Clear filters
                  </button>
                </div>
              )}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="bg-surface text-xs text-muted">
                  <tr>
                    {[
                      "Reported target",
                      "Reporter",
                      "Reason",
                      "Status",
                      "Submitted",
                      "Actions",
                    ].map((heading) => (
                      <th
                        key={heading}
                        className="whitespace-nowrap px-4 py-3 font-medium"
                      >
                        {heading}
                      </th>
                    ))}
                  </tr>
                </thead>

                <tbody className="divide-y divide-divider">
                  {reports.data.reports.map((report) => (
                    <tr
                      key={report.id}
                      className="transition hover:bg-surface/60"
                    >
                      <td className="px-4 py-4">
                        <div className="flex min-w-44 items-center gap-3">
                          <div className="rounded-lg bg-primary/10 p-2.5 text-primary">
                            {report.targetType === "USER" ? (
                              <UserRound size={20} />
                            ) : (
                              <FolderKanban size={20} />
                            )}
                          </div>

                          <div className="min-w-0">
                            <p className="max-w-52 break-words font-semibold text-heading">
                              {report.targetLabel}
                            </p>

                            <p className="mt-1 text-xs text-muted">
                              {report.targetType === "USER"
                                ? "User report"
                                : "Project report"}
                            </p>
                          </div>
                        </div>
                      </td>

                      <td className="px-4 py-4">
                        {report.reporter ? (
                          <>
                            <p className="whitespace-nowrap text-sm font-medium text-heading">
                              {report.reporter.fullName}
                            </p>

                            <p className="text-xs text-muted">
                              @{report.reporter.username}
                            </p>
                          </>
                        ) : (
                          <p className="text-xs text-muted">
                            Unavailable
                          </p>
                        )}
                      </td>

                      <td className="px-4 py-4">
                        <p className="min-w-28 text-xs text-muted">
                          {REPORT_REASONS[report.reason]}
                        </p>
                      </td>

                      <td className="px-4 py-4">
                        <ReportStatusBadge
                          status={report.status}
                        />
                      </td>

                      <td className="whitespace-nowrap px-4 py-4 text-xs text-muted">
                        {formatDate(report.createdAt)}
                      </td>

                      <td className="px-4 py-4">
                        <button
                          type="button"
                          aria-label={`View report for ${report.targetLabel}`}
                          onClick={() =>
                            setSelectedReportId(report.id)
                          }
                          className="flex items-center gap-2 whitespace-nowrap rounded-lg border border-divider px-3 py-2 text-xs font-semibold text-primary hover:border-primary/40 hover:bg-primary/5"
                        >
                          <Eye size={16} />
                          View report
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}

          <Pagination
            pagination={reports.data.pagination}
            disabled={busy || reports.error !== null}
            onPageChange={setPage}
            onLimitChange={(size) => {
              setLimit(size);
              setPage(1);
            }}
          />
        </section>
      )}

      {selectedReportId && (
        <ReportDetailsDialog
          key={selectedReportId}
          reportId={selectedReportId}
          onClose={() =>
            setSelectedReportId(null)
          }
          onUpdated={refreshAll}
        />
      )}
    </>
  );
}

export default function ReportsPage() {
  const [activeTab, setActiveTab] =
    useState<ActiveTab>("reports");

  return (
    <>
      <PageHeader
        title="Reports and moderation"
        description="Investigate safety reports, manage review decisions and inspect administrator moderation history."
      />

      <div className="mb-6 flex flex-wrap gap-2 border-b border-divider pb-3">
        <button
          type="button"
          aria-pressed={activeTab === "reports"}
          onClick={() => setActiveTab("reports")}
          className={`flex items-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold transition ${
            activeTab === "reports"
              ? "bg-primary text-white"
              : "bg-white text-muted hover:bg-primary/5 hover:text-primary"
          }`}
        >
          <Flag size={18} />
          Submitted reports
        </button>

        <button
          type="button"
          aria-pressed={activeTab === "history"}
          onClick={() => setActiveTab("history")}
          className={`flex items-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold transition ${
            activeTab === "history"
              ? "bg-primary text-white"
              : "bg-white text-muted hover:bg-primary/5 hover:text-primary"
          }`}
        >
          <History size={18} />
          Moderation history
        </button>
      </div>

      {activeTab === "reports" ? (
        <ReportsPanel />
      ) : (
        <ModerationLogsPanel />
      )}
    </>
  );
}