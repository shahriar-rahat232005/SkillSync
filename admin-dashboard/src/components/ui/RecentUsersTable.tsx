import { Link } from "react-router-dom";

import {
  ArrowRight,
  UsersRound,
} from "lucide-react";

import type { RecentUser } from "../../types/analytics";

import { formatDate } from "../../utils/formatters";

import UserAvatar from "./UserAvatar";
import StatusBadge from "./StatusBadge";
import EmptyState from "./EmptyState";

interface RecentUsersTableProps {
  users: RecentUser[];
}

export default function RecentUsersTable({
  users,
}: RecentUsersTableProps) {
  return (
    <section className="min-w-0 overflow-hidden rounded-2xl border border-divider bg-white shadow-sm">
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-divider p-5">
        <div>
          <h2 className="font-semibold text-heading">
            Recent users
          </h2>

          <p className="mt-1 text-xs text-muted">
            Latest registered accounts
          </p>
        </div>

        <Link
          to="/users"
          className="flex items-center gap-1.5 text-xs font-semibold text-primary hover:underline"
        >
          View all
          <ArrowRight size={15} />
        </Link>
      </div>

      {users.length === 0 ? (
        <EmptyState
          icon={UsersRound}
          title="No registered users"
        />
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-left text-sm">
            <thead className="bg-surface text-xs text-muted">
              <tr>
                <th className="px-5 py-3 font-medium">
                  User
                </th>

                <th className="px-4 py-3 font-medium">
                  Role
                </th>

                <th className="px-4 py-3 font-medium">
                  Verification
                </th>

                <th className="whitespace-nowrap px-5 py-3 font-medium">
                  Joined
                </th>
              </tr>
            </thead>

            <tbody className="divide-y divide-divider">
              {users.map((user) => (
                <tr
                  key={user.id}
                  className="transition hover:bg-surface/60"
                >
                  <td className="px-5 py-4">
                    <div className="flex min-w-40 items-center gap-3">
                      <UserAvatar
                        name={user.fullName}
                        imageUrl={user.profileImageUrl}
                        className="h-9 w-9 text-xs"
                      />

                      <div className="min-w-0">
                        <p className="font-medium text-heading">
                          {user.fullName}
                        </p>

                        <p className="mt-1 text-xs text-muted">
                          @{user.username}
                        </p>
                      </div>
                    </div>
                  </td>

                  <td className="px-4 py-4">
                    <StatusBadge status={user.role} />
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

                  <td className="whitespace-nowrap px-5 py-4 text-xs text-muted">
                    {formatDate(user.createdAt)}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}