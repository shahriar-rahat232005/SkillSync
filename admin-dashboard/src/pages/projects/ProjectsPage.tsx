import {
  useCallback,
  useState,
} from "react";

import type { FormEvent } from "react";

import {
  Search,
  FolderKanban,
  Eye,
  FilterX,
  AlertCircle,
  LoaderCircle,
} from "lucide-react";

import type { ProjectStatus } from "../../types/projects";
import type { SortOrder } from "../../types/users";

import { useApiQuery } from "../../hooks/useApiQuery";
import { projectsService } from "../../services/projects.service";

import {
  formatDate,
  formatNumber,
} from "../../utils/formatters";

import PageHeader from "../../components/ui/PageHeader";
import PageLoader from "../../components/ui/PageLoader";
import ErrorState from "../../components/ui/ErrorState";
import EmptyState from "../../components/ui/EmptyState";
import RefreshButton from "../../components/ui/RefreshButton";
import StatusBadge from "../../components/ui/StatusBadge";
import UserAvatar from "../../components/ui/UserAvatar";
import Pagination from "../../components/ui/Pagination";

import ProjectDetailsDialog from "./ProjectDetailsDialog";

const selectStyle =
  "w-full rounded-xl border border-divider bg-white px-3 py-2.5 text-sm text-heading outline-none focus:border-primary focus:ring-2 focus:ring-primary/10";

export default function ProjectsPage() {
  const [searchInput, setSearchInput] =
    useState("");

  const [search, setSearch] =
    useState("");

  const [category, setCategory] =
    useState("");

  const [status, setStatus] =
    useState<ProjectStatus | "">("");

  const [sort, setSort] =
    useState<SortOrder>("newest");

  const [page, setPage] =
    useState(1);

  const [limit, setLimit] =
    useState(10);

  const [selectedProjectId, setSelectedProjectId] =
    useState<string | null>(null);

  const query = useCallback(
    (signal: AbortSignal) =>
      projectsService.getProjects(
        {
          page,
          limit,
          sort,
          search: search || undefined,
          category: category || undefined,
          status: status || undefined,
        },
        signal,
      ),
    [
      page,
      limit,
      search,
      category,
      status,
      sort,
    ],
  );

  const {
    data,
    error,
    isLoading,
    isRefreshing,
    refresh,
  } = useApiQuery(query);

  const busy = isLoading || isRefreshing;

  const hasFilters =
    search.length > 0 ||
    category !== "" ||
    status !== "" ||
    sort !== "newest";

  const categories = Array.from(
    new Set([
      "PROGRAMMING",
      "TECHNICAL",
      ...(data?.projects.map(
        (project) => project.category,
      ) || []),
      ...(category ? [category] : []),
    ]),
  ).sort();

  function handleSearch(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    const nextSearch = searchInput.trim();

    if (nextSearch === search && page === 1) {
      refresh();
      return;
    }

    setSearch(nextSearch);
    setPage(1);
  }

  function clearFilters() {
    setSearchInput("");
    setSearch("");
    setCategory("");
    setStatus("");
    setSort("newest");
    setPage(1);
  }

  return (
    <>
      <PageHeader
        title="Project management"
        description="Browse registered projects, inspect collaboration activity and manage project visibility."
        actions={
          <RefreshButton
            onClick={refresh}
            loading={busy}
          />
        }
      />

      <section className="mb-5 rounded-2xl border border-divider bg-white p-5 shadow-sm">
        <div className="flex items-center gap-3">
          <div className="rounded-xl bg-primary/10 p-3 text-primary">
            <FolderKanban size={24} />
          </div>

          <div>
            <p className="text-xs font-medium text-muted">
              {hasFilters
                ? "Matching projects"
                : "Registered projects"}
            </p>

            <p className="mt-1 text-2xl font-bold text-heading">
              {data
                ? formatNumber(data.pagination.total)
                : "—"}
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
              aria-label="Search projects"
              value={searchInput}
              maxLength={191}
              onChange={(event) =>
                setSearchInput(event.target.value)
              }
              placeholder="Search projects..."
              className="w-full rounded-xl border border-divider bg-white py-2.5 pl-10 pr-4 text-sm text-heading outline-none focus:border-primary focus:ring-2 focus:ring-primary/10"
            />
          </div>

          <button
            type="submit"
            disabled={busy}
            className="flex items-center justify-center gap-2 rounded-xl bg-primary px-5 py-2.5 text-sm font-semibold text-white transition hover:bg-primary-dark disabled:opacity-50"
          >
            <Search size={17} />
            Search
          </button>
        </form>

        <div className="mt-4 grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
          <div>
            <label
              htmlFor="project-category"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Category
            </label>

            <select
              id="project-category"
              value={category}
              onChange={(event) => {
                setCategory(event.target.value);
                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="">
                All categories
              </option>

              {categories.map((item) => (
                <option
                  key={item}
                  value={item}
                >
                  {item.replaceAll("_", " ")}
                </option>
              ))}
            </select>
          </div>

          <div>
            <label
              htmlFor="project-status"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Project status
            </label>

            <select
              id="project-status"
              value={status}
              onChange={(event) => {
                setStatus(
                  event.target.value as ProjectStatus | "",
                );

                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="">
                All statuses
              </option>

              <option value="OPEN">
                Open
              </option>

              <option value="IN_PROGRESS">
                In progress
              </option>

              <option value="COMPLETED">
                Completed
              </option>

              <option value="CANCELLED">
                Cancelled
              </option>
            </select>
          </div>

          <div>
            <label
              htmlFor="project-sort"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Sort order
            </label>

            <select
              id="project-sort"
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
              onClick={clearFilters}
              disabled={
                !hasFilters &&
                searchInput.length === 0
              }
              className="flex w-full items-center justify-center gap-2 rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-muted transition hover:border-primary hover:text-primary disabled:cursor-not-allowed disabled:opacity-40"
            >
              <FilterX size={17} />
              Clear filters
            </button>
          </div>
        </div>
      </section>

      {isLoading && !data && (
        <PageLoader message="Loading registered projects..." />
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
          className="mb-5 flex items-start gap-2 rounded-xl bg-amber-50 p-4 text-sm text-amber-800"
        >
          <AlertCircle
            size={19}
            className="shrink-0"
          />

          <p>
            Unable to refresh the project list.
            Previously loaded records are displayed.
            {" "}{error}
          </p>
        </div>
      )}

      {data && (
        <section
          aria-busy={busy}
          className="min-w-0 overflow-hidden rounded-2xl border border-divider bg-white shadow-sm"
        >
          <div className="flex items-center justify-between gap-3 border-b border-divider p-5">
            <div>
              <h2 className="font-semibold text-heading">
                Registered projects
              </h2>

              <p className="mt-1 text-xs text-muted">
                Select a project to inspect details
                and visibility controls.
              </p>
            </div>

            {isRefreshing && (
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

          {data.projects.length === 0 ? (
            <div className="p-6">
              <EmptyState
                icon={FolderKanban}
                title="No projects found"
                description={
                  hasFilters
                    ? "Try another search or clear the selected filters."
                    : "Registered projects will appear here."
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
                    <th className="px-5 py-3 font-medium">
                      Project
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Owner
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Category
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Status
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Engagement
                    </th>

                    <th className="whitespace-nowrap px-4 py-3 font-medium">
                      Created
                    </th>

                    <th className="px-5 py-3 text-right font-medium">
                      Actions
                    </th>
                  </tr>
                </thead>

                <tbody className="divide-y divide-divider">
                  {data.projects.map((project) => (
                    <tr
                      key={project.id}
                      className="transition hover:bg-surface/60"
                    >
                      <td className="px-5 py-4">
                        <div className="flex min-w-48 items-center gap-3">
                          {project.coverImageUrl ? (
                            <img
                              src={project.coverImageUrl}
                              alt=""
                              loading="lazy"
                              referrerPolicy="no-referrer"
                              className="h-11 w-11 shrink-0 rounded-lg border border-divider object-cover"
                            />
                          ) : (
                            <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-primary/10 text-primary">
                              <FolderKanban size={20} />
                            </div>
                          )}

                          <div className="min-w-0">
                            <p className="max-w-56 break-words font-semibold text-heading">
                              {project.title}
                            </p>

                            <p className="mt-1 text-xs text-muted">
                              Team size:{" "}
                              {formatNumber(project.teamSize)}
                            </p>
                          </div>
                        </div>
                      </td>

                      <td className="px-4 py-4">
                        <div className="flex min-w-36 items-center gap-2">
                          <UserAvatar
                            name={project.owner.fullName}
                            imageUrl={project.owner.profileImageUrl}
                            className="h-8 w-8 text-xs"
                          />

                          <div>
                            <p className="text-xs font-medium text-heading">
                              {project.owner.fullName}
                            </p>

                            <p className="text-xs text-muted">
                              @{project.owner.username}
                            </p>
                          </div>
                        </div>
                      </td>

                      <td className="px-4 py-4 text-xs text-muted">
                        {project.category.replaceAll("_", " ")}
                      </td>

                      <td className="px-4 py-4">
                        <StatusBadge
                          status={project.status}
                        />
                      </td>

                      <td className="px-4 py-4">
                        <div className="space-y-1 whitespace-nowrap text-xs text-muted">
                          <p>
                            {formatNumber(project._count.likes)}
                            {" "}likes
                          </p>

                          <p>
                            {formatNumber(project._count.comments)}
                            {" "}comments
                          </p>

                          <p>
                            {formatNumber(project._count.joinRequests)}
                            {" "}requests
                          </p>
                        </div>
                      </td>

                      <td className="whitespace-nowrap px-4 py-4 text-xs text-muted">
                        {formatDate(project.createdAt)}
                      </td>

                      <td className="px-5 py-4">
                        <div className="flex justify-end">
                          <button
                            type="button"
                            aria-label={`View details for ${project.title}`}
                            onClick={() =>
                              setSelectedProjectId(project.id)
                            }
                            className="flex items-center gap-2 whitespace-nowrap rounded-lg border border-divider px-3 py-2 text-xs font-semibold text-primary transition hover:border-primary/40 hover:bg-primary/5"
                          >
                            <Eye size={16} />
                            View details
                          </button>
                        </div>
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

      {selectedProjectId && (
        <ProjectDetailsDialog
          key={selectedProjectId}
          projectId={selectedProjectId}
          onClose={() =>
            setSelectedProjectId(null)
          }
          onUpdated={refresh}
        />
      )}
    </>
  );
}