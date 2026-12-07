import {
  useCallback,
  useState,
} from "react";

import type { FormEvent } from "react";

import {
  Search,
  UsersRound,
  Eye,
  FilterX,
  AlertCircle,
  LoaderCircle,
} from "lucide-react";

import type {
  UserRole,
  VerificationFilter,
  SortOrder,
} from "../../types/users";

import { useApiQuery } from "../../hooks/useApiQuery";

import { usersService } from "../../services/users.service";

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

import UserDetailsDialog from "./UserDetailsDialog";

const selectStyle =
  "w-full rounded-xl border border-divider bg-white px-3 py-2.5 text-sm text-heading outline-none focus:border-primary focus:ring-2 focus:ring-primary/10";

export default function UsersPage() {
  const [searchInput, setSearchInput] =
    useState("");

  const [search, setSearch] =
    useState("");

  const [role, setRole] =
    useState<UserRole | "">("");

  const [verification, setVerification] =
    useState<VerificationFilter>("");

  const [sort, setSort] =
    useState<SortOrder>("newest");

  const [page, setPage] =
    useState(1);

  const [limit, setLimit] =
    useState(10);

  const [selectedUserId, setSelectedUserId] =
    useState<string | null>(null);

  const query = useCallback(
    (signal: AbortSignal) =>
      usersService.getUsers(
        {
          page,
          limit,
          sort,
          search: search || undefined,
          role: role || undefined,
          verification:
            verification || undefined,
        },
        signal,
      ),
    [
      page,
      limit,
      search,
      role,
      verification,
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
    role !== "" ||
    verification !== "" ||
    sort !== "newest";

  function handleSearch(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    const nextSearch =
      searchInput.trim();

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
    setRole("");
    setVerification("");
    setSort("newest");
    setPage(1);
  }

  return (
    <>
      <PageHeader
        title="User management"
        description="Search registered accounts, inspect user activity and manage account access."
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
            <UsersRound size={24} />
          </div>

          <div>
            <p className="text-xs font-medium text-muted">
              {hasFilters
                ? "Matching accounts"
                : "Registered accounts"}
            </p>

            <p className="mt-1 text-2xl font-bold text-heading">
              {data
                ? formatNumber(
                    data.pagination.total,
                  )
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
              aria-label="Search registered users"
              value={searchInput}
              maxLength={191}
              onChange={(event) =>
                setSearchInput(
                  event.target.value,
                )
              }
              placeholder="Search by name, username or email..."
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
              htmlFor="user-role"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Account role
            </label>

            <select
              id="user-role"
              value={role}
              onChange={(event) => {
                setRole(
                  event.target.value as
                    | UserRole
                    | "",
                );

                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="">
                All roles
              </option>

              <option value="USER">
                Regular users
              </option>

              <option value="ADMIN">
                Administrators
              </option>
            </select>
          </div>

          <div>
            <label
              htmlFor="user-verification"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Email verification
            </label>

            <select
              id="user-verification"
              value={verification}
              onChange={(event) => {
                setVerification(
                  event.target
                    .value as VerificationFilter,
                );

                setPage(1);
              }}
              className={selectStyle}
            >
              <option value="">
                All accounts
              </option>

              <option value="verified">
                Verified
              </option>

              <option value="unverified">
                Unverified
              </option>
            </select>
          </div>

          <div>
            <label
              htmlFor="user-sort"
              className="mb-1.5 block text-xs font-medium text-muted"
            >
              Sort order
            </label>

            <select
              id="user-sort"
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
        <PageLoader message="Loading registered users..." />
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
            Unable to refresh the user list.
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
                Registered users
              </h2>

              <p className="mt-1 text-xs text-muted">
                Select an account to view details
                and moderation controls.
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

          {data.users.length === 0 ? (
            <div className="p-6">
              <EmptyState
                icon={UsersRound}
                title="No users found"
                description={
                  hasFilters
                    ? "Try a different search or clear the selected filters."
                    : "Registered accounts will appear here."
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
                      User
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Email
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Role
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Verification
                    </th>

                    <th className="px-4 py-3 font-medium">
                      Projects
                    </th>

                    <th className="whitespace-nowrap px-4 py-3 font-medium">
                      Registered
                    </th>

                    <th className="px-5 py-3 text-right font-medium">
                      Actions
                    </th>
                  </tr>
                </thead>

                <tbody className="divide-y divide-divider">
                  {data.users.map((user) => (
                    <tr
                      key={user.id}
                      className="transition hover:bg-surface/60"
                    >
                      <td className="px-5 py-4">
                        <div className="flex min-w-40 items-center gap-3">
                          <UserAvatar
                            name={user.fullName}
                            imageUrl={
                              user.profileImageUrl
                            }
                            className="h-10 w-10 text-xs"
                          />

                          <div className="min-w-0">
                            <p className="font-semibold text-heading">
                              {user.fullName}
                            </p>

                            <p className="mt-1 text-xs text-muted">
                              @{user.username}
                            </p>
                          </div>
                        </div>
                      </td>

                      <td className="px-4 py-4">
                        <p className="max-w-56 break-all text-xs text-muted">
                          {user.email}
                        </p>
                      </td>

                      <td className="px-4 py-4">
                        <StatusBadge
                          status={user.role}
                        />
                      </td>

                      <td className="px-4 py-4">
                        <StatusBadge
                          status={
                            user.isEmailVerified
                              ? "VERIFIED"
                              : "UNVERIFIED"
                          }
                        />
                      </td>

                      <td className="px-4 py-4 font-medium text-heading">
                        {formatNumber(
                          user._count.ownedProjects,
                        )}
                      </td>

                      <td className="whitespace-nowrap px-4 py-4 text-xs text-muted">
                        {formatDate(
                          user.createdAt,
                        )}
                      </td>

                      <td className="px-5 py-4">
                        <div className="flex justify-end">
                          <button
                            type="button"
                            aria-label={`View details for ${user.username}`}
                            onClick={() =>
                              setSelectedUserId(
                                user.id,
                              )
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

      {selectedUserId && (
        <UserDetailsDialog
          key={selectedUserId}
          userId={selectedUserId}
          onClose={() =>
            setSelectedUserId(null)
          }
          onUpdated={refresh}
        />
      )}
    </>
  );
}