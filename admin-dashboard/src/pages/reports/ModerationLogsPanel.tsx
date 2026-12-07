import {
  useCallback,
  useState,
} from "react";

import {
  History,
  Eye,
  ShieldAlert,
  ShieldCheck,
  EyeOff,
  CheckCircle2,
  XCircle,
  AlertCircle,
} from "lucide-react";

import { useApiQuery } from "../../hooks/useApiQuery";

import { reportsService } from "../../services/reports.service";

import {
  MODERATION_ACTIONS,
  type ModerationLog,
  type ModerationAction,
} from "../../types/reports";

import {
  formatDateTime,
  formatNumber,
} from "../../utils/formatters";

import Pagination from "../../components/ui/Pagination";
import PageLoader from "../../components/ui/PageLoader";
import ErrorState from "../../components/ui/ErrorState";
import EmptyState from "../../components/ui/EmptyState";
import RefreshButton from "../../components/ui/RefreshButton";
import Modal from "../../components/ui/Modal";

const actionStyles = {
  SUSPEND_USER: {
    icon: ShieldAlert,
    color: "bg-red-50 text-red-700",
  },
  RESTORE_USER: {
    icon: ShieldCheck,
    color: "bg-green-50 text-green-700",
  },
  HIDE_PROJECT: {
    icon: EyeOff,
    color: "bg-red-50 text-red-700",
  },
  RESTORE_PROJECT: {
    icon: Eye,
    color: "bg-green-50 text-green-700",
  },
  RESOLVE_REPORT: {
    icon: CheckCircle2,
    color: "bg-green-50 text-green-700",
  },
  DISMISS_REPORT: {
    icon: XCircle,
    color: "bg-slate-100 text-slate-600",
  },
};

function ActionBadge({
  action,
}: {
  action: ModerationAction;
}) {
  const style = actionStyles[action];

  if (!style) {
    return (
      <span className="text-xs text-muted">
        {action}
      </span>
    );
  }

  const Icon = style.icon;

  return (
    <span
      className={`inline-flex items-center gap-1.5 whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-medium ${style.color}`}
    >
      <Icon size={14} />

      {MODERATION_ACTIONS[action]}
    </span>
  );
}

export default function ModerationLogsPanel() {
  const [page, setPage] = useState(1);
  const [limit, setLimit] = useState(10);

  const [selectedLog, setSelectedLog] =
    useState<ModerationLog | null>(null);

  const query = useCallback(
    (signal: AbortSignal) =>
      reportsService.getModerationLogs(
        page,
        limit,
        signal,
      ),
    [page, limit],
  );

  const {
    data,
    error,
    isLoading,
    isRefreshing,
    refresh,
  } = useApiQuery(query);

  const busy = isLoading || isRefreshing;

  return (
    <>
      <section className="mb-5 flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-divider bg-white p-5 shadow-sm">
        <div className="flex items-center gap-3">
          <div className="rounded-xl bg-primary/10 p-3 text-primary">
            <History size={25} />
          </div>

          <div>
            <h2 className="font-semibold text-heading">
              Moderation audit history
            </h2>

            <p className="mt-1 text-xs text-muted">
              {data
                ? `${formatNumber(data.pagination.total)} recorded actions`
                : "Administrator moderation records"}
            </p>
          </div>
        </div>

        <RefreshButton
          onClick={refresh}
          loading={busy}
        />
      </section>

      {isLoading && !data && (
        <PageLoader message="Loading moderation history..." />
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
          className="mb-4 flex items-start gap-2 rounded-xl bg-amber-50 p-3 text-sm text-amber-800"
        >
          <AlertCircle
            size={18}
            className="shrink-0"
          />

          Unable to refresh moderation history.
          {" "}{error}
        </div>
      )}

      {data && (
        <section
          aria-busy={busy}
          className="min-w-0 overflow-hidden rounded-2xl border border-divider bg-white shadow-sm"
        >
          {data.logs.length === 0 ? (
            <div className="p-6">
              <EmptyState
                icon={History}
                title="No moderation records"
                description="Administrator moderation actions will appear here."
              />
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="bg-surface text-xs text-muted">
                  <tr>
                    {[
                      "Action",
                      "Administrator",
                      "Target ID",
                      "Reason",
                      "Date",
                      "Details",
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
                  {data.logs.map((log) => (
                    <tr
                      key={log.id}
                      className="hover:bg-surface/60"
                    >
                      <td className="px-4 py-4">
                        <ActionBadge
                          action={log.action}
                        />
                      </td>

                      <td className="px-4 py-4">
                        <p className="whitespace-nowrap text-sm font-medium text-heading">
                          {log.admin?.fullName ||
                            "Unavailable"}
                        </p>

                        {log.admin && (
                          <p className="text-xs text-muted">
                            @{log.admin.username}
                          </p>
                        )}
                      </td>

                      <td className="px-4 py-4">
                        <p className="max-w-40 truncate font-mono text-xs text-muted">
                          {log.targetId}
                        </p>
                      </td>

                      <td className="px-4 py-4">
                        <p className="max-w-56 truncate text-xs text-muted">
                          {log.reason}
                        </p>
                      </td>

                      <td className="whitespace-nowrap px-4 py-4 text-xs text-muted">
                        {formatDateTime(log.createdAt)}
                      </td>

                      <td className="px-4 py-4">
                        <button
                          type="button"
                          onClick={() => setSelectedLog(log)}
                          className="flex items-center gap-2 whitespace-nowrap rounded-lg border border-divider px-3 py-2 text-xs font-semibold text-primary hover:bg-primary/5"
                        >
                          <Eye size={16} />
                          View details
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}

          <Pagination
            pagination={data.pagination}
            disabled={busy || error !== null}
            onPageChange={setPage}
            onLimitChange={(size) => {
              setLimit(size);
              setPage(1);
            }}
          />
        </section>
      )}

      {selectedLog && (
        <Modal
          title="Moderation record"
          description="Recorded administrator action."
          onClose={() => setSelectedLog(null)}
        >
          <ActionBadge
            action={selectedLog.action}
          />

          <dl className="mt-5 space-y-4">
            {[
              {
                label: "Record ID",
                value: selectedLog.id,
              },
              {
                label: "Target ID",
                value: selectedLog.targetId,
              },
              {
                label: "Administrator",
                value: selectedLog.admin
                  ? `${selectedLog.admin.fullName} (@${selectedLog.admin.username})`
                  : "Unavailable",
              },
              {
                label: "Recorded at",
                value: formatDateTime(
                  selectedLog.createdAt,
                ),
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

          <div className="mt-5 rounded-xl border border-divider bg-surface p-4">
            <p className="text-xs font-medium text-muted">
              Recorded reason
            </p>

            <p className="mt-2 whitespace-pre-wrap break-words text-sm leading-relaxed text-heading">
              {selectedLog.reason}
            </p>
          </div>

          <div className="mt-6 flex justify-end">
            <button
              type="button"
              onClick={() => setSelectedLog(null)}
              className="rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-heading hover:bg-surface"
            >
              Close
            </button>
          </div>
        </Modal>
      )}
    </>
  );
}