import {
  useCallback,
  useState,
} from "react";

import {
  Eye,
  EyeOff,
  Heart,
  MessageCircle,
  Star,
  Paperclip,
  UsersRound,
  CheckCircle2,
  RefreshCw,
  FolderKanban,
} from "lucide-react";

import { useApiQuery } from "../../hooks/useApiQuery";
import { projectsService } from "../../services/projects.service";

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

interface ProjectDetailsDialogProps {
  projectId: string;
  onClose: () => void;
  onUpdated: () => void;
}

export default function ProjectDetailsDialog({
  projectId,
  onClose,
  onUpdated,
}: ProjectDetailsDialogProps) {
  const [moderating, setModerating] =
    useState(false);

  const [notice, setNotice] =
    useState<string | null>(null);

  const query = useCallback(
    (signal: AbortSignal) =>
      projectsService.getProjectDetails(
        projectId,
        signal,
      ),
    [projectId],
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
    !isLoading &&
    !isRefreshing;

  async function handleModeration(
    reason: string,
  ) {
    if (!data || !canModerate) {
      throw new Error(
        "Project information is not currently available.",
      );
    }

    const hide = !data.visibility.isHidden;

    await projectsService.updateVisibility(
      projectId,
      hide,
      reason,
    );

    setNotice(
      hide
        ? "Project hidden successfully."
        : "Project restored successfully.",
    );

    setModerating(false);

    refresh();
    onUpdated();
  }

  return (
    <>
      <Modal
        title="Project details"
        description="Inspect project information, engagement and moderation status."
        onClose={onClose}
        busy={moderating}
        wide
      >
        {isLoading && !data && (
          <PageLoader message="Loading project details..." />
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
            Unable to refresh project details.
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
            {data.project.coverImageUrl && (
              <img
                src={data.project.coverImageUrl}
                alt={`${data.project.title} cover`}
                className="mb-5 h-48 w-full rounded-xl border border-divider object-cover sm:h-56"
                referrerPolicy="no-referrer"
              />
            )}

            <div className="flex items-start gap-4">
              <div className="rounded-xl bg-primary/10 p-3 text-primary">
                <FolderKanban size={26} />
              </div>

              <div className="min-w-0 flex-1">
                <h3 className="break-words text-xl font-bold text-heading">
                  {data.project.title}
                </h3>

                <p className="mt-1 text-sm text-muted">
                  {data.project.category.replaceAll("_", " ")}
                </p>

                <div className="mt-3 flex flex-wrap gap-2">
                  <StatusBadge
                    status={data.project.status}
                  />

                  <span
                    className={`rounded-full px-3 py-1 text-xs font-medium ${
                      data.visibility.isHidden
                        ? "bg-red-100 text-red-700"
                        : "bg-green-100 text-green-700"
                    }`}
                  >
                    {data.visibility.isHidden
                      ? "Hidden"
                      : "Visible"}
                  </span>
                </div>
              </div>

              <button
                type="button"
                aria-label="Refresh project details"
                disabled={isRefreshing}
                onClick={refresh}
                className="rounded-lg border border-divider p-2 text-muted hover:text-primary disabled:opacity-50"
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
              Project owner
            </h3>

            <div className="flex items-center gap-3 rounded-xl border border-divider bg-surface p-4">
              <UserAvatar
                name={data.project.owner.fullName}
                imageUrl={data.project.owner.profileImageUrl}
                className="h-12 w-12"
              />

              <div className="min-w-0">
                <p className="break-words font-semibold text-heading">
                  {data.project.owner.fullName}
                </p>

                <p className="break-all text-sm text-muted">
                  @{data.project.owner.username}
                </p>
              </div>
            </div>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Description
            </h3>

            <div className="whitespace-pre-wrap break-words rounded-xl border border-divider p-4 text-sm leading-relaxed text-heading">
              {data.project.description ||
                "No description available."}
            </div>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Project information
            </h3>

            <dl className="grid gap-4 rounded-xl border border-divider p-4 sm:grid-cols-2">
              {[
                {
                  label: "Category",
                  value: data.project.category.replaceAll("_", " "),
                },
                {
                  label: "Team size",
                  value: formatNumber(data.project.teamSize),
                },
                {
                  label: "Location",
                  value: data.project.location || "Not specified",
                },
                {
                  label: "Deadline",
                  value: data.project.deadline
                    ? formatDateTime(data.project.deadline)
                    : "Not specified",
                },
                {
                  label: "Created",
                  value: formatDateTime(data.project.createdAt),
                },
                {
                  label: "Last updated",
                  value: formatDateTime(data.project.updatedAt),
                },
                {
                  label: "Project ID",
                  value: data.project.id,
                },
              ].map((item) => (
                <div key={item.label}>
                  <dt className="text-xs text-muted">
                    {item.label}
                  </dt>

                  <dd className="mt-1 break-words text-sm font-medium text-heading">
                    {item.value}
                  </dd>
                </div>
              ))}
            </dl>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Required skills
            </h3>

            <div className="flex flex-wrap gap-2">
              {data.project.requiredSkills.length === 0 ? (
                <p className="text-sm text-muted">
                  No required skills specified.
                </p>
              ) : (
                data.project.requiredSkills.map((skill) => (
                  <span
                    key={skill.id}
                    className="rounded-full bg-primary/10 px-3 py-1.5 text-xs font-medium text-primary"
                  >
                    {skill.skillName}
                  </span>
                ))
              )}
            </div>

            <h3 className="mb-3 mt-6 font-semibold text-heading">
              Project engagement
            </h3>

            <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
              {[
                {
                  label: "Join requests",
                  value: data.project._count.joinRequests,
                  icon: UsersRound,
                },
                {
                  label: "Likes",
                  value: data.project._count.likes,
                  icon: Heart,
                },
                {
                  label: "Comments",
                  value: data.project._count.comments,
                  icon: MessageCircle,
                },
                {
                  label: "Ratings",
                  value: data.project._count.ratings,
                  icon: Star,
                },
                {
                  label: "Attachments",
                  value: data.project._count.attachments,
                  icon: Paperclip,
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
              Project moderation
            </h3>

            <section
              className={`rounded-xl border p-4 ${
                data.visibility.isHidden
                  ? "border-red-200 bg-red-50"
                  : "border-green-200 bg-green-50"
              }`}
            >
              <div className="flex items-center gap-2">
                {data.visibility.isHidden ? (
                  <EyeOff
                    size={21}
                    className="text-red-600"
                  />
                ) : (
                  <Eye
                    size={21}
                    className="text-green-600"
                  />
                )}

                <p className="font-semibold text-heading">
                  {data.visibility.isHidden
                    ? "Project hidden"
                    : "Project visible"}
                </p>
              </div>

              {data.visibility.isHidden ? (
                <>
                  <p className="mt-3 text-xs font-medium text-muted">
                    Moderation reason
                  </p>

                  <p className="mt-1 whitespace-pre-wrap break-words text-sm text-heading">
                    {data.visibility.moderationReason ||
                      "No reason available"}
                  </p>

                  <p className="mt-3 text-xs text-muted">
                    Hidden at:{" "}
                    {data.visibility.hiddenAt
                      ? formatDateTime(data.visibility.hiddenAt)
                      : "Not available"}
                  </p>
                </>
              ) : (
                <p className="mt-2 text-sm text-muted">
                  This project is not hidden by an administrator.
                  Normal project lifecycle restrictions still apply.
                </p>
              )}
            </section>

            <div className="mt-6 flex flex-wrap justify-end gap-3">
              <button
                type="button"
                onClick={onClose}
                className="rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-heading hover:bg-surface"
              >
                Close
              </button>

              <button
                type="button"
                disabled={!canModerate}
                onClick={() => {
                  setNotice(null);
                  setModerating(true);
                }}
                className={`flex items-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-50 ${
                  data.visibility.isHidden
                    ? "bg-green-600 hover:bg-green-700"
                    : "bg-red-600 hover:bg-red-700"
                }`}
              >
                {data.visibility.isHidden ? (
                  <Eye size={18} />
                ) : (
                  <EyeOff size={18} />
                )}

                {data.visibility.isHidden
                  ? "Restore project"
                  : "Hide project"}
              </button>
            </div>
          </>
        )}
      </Modal>

      {moderating && data && (
        <ModerationDialog
          title={
            data.visibility.isHidden
              ? "Restore project"
              : "Hide project"
          }
          targetName={data.project.title}
          description={
            data.visibility.isHidden
              ? "Remove the moderation restriction and restore normal project visibility."
              : "Hide this project from normal platform access. Existing project data, likes, comments and collaboration records will be preserved."
          }
          actionLabel={
            data.visibility.isHidden
              ? "Restore project"
              : "Hide project"
          }
          destructive={!data.visibility.isHidden}
          onConfirm={handleModeration}
          onClose={() => setModerating(false)}
        />
      )}
    </>
  );
}