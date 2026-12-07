import { Link } from "react-router-dom";

import {
  ArrowRight,
  FolderKanban,
} from "lucide-react";

import type { RecentProject } from "../../types/analytics";

import {
  formatDate,
  formatEnum,
} from "../../utils/formatters";

import StatusBadge from "./StatusBadge";
import EmptyState from "./EmptyState";

interface RecentProjectsTableProps {
  projects: RecentProject[];
}

export default function RecentProjectsTable({
  projects,
}: RecentProjectsTableProps) {
  return (
    <section className="min-w-0 overflow-hidden rounded-2xl border border-divider bg-white shadow-sm">
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-divider p-5">
        <div>
          <h2 className="font-semibold text-heading">
            Recent projects
          </h2>

          <p className="mt-1 text-xs text-muted">
            Latest collaboration projects
          </p>
        </div>

        <Link
          to="/projects"
          className="flex items-center gap-1.5 text-xs font-semibold text-primary hover:underline"
        >
          View all
          <ArrowRight size={15} />
        </Link>
      </div>

      {projects.length === 0 ? (
        <EmptyState
          icon={FolderKanban}
          title="No projects available"
        />
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-left text-sm">
            <thead className="bg-surface text-xs text-muted">
              <tr>
                <th className="px-5 py-3 font-medium">
                  Project
                </th>

                <th className="px-4 py-3 font-medium">
                  Category
                </th>

                <th className="px-4 py-3 font-medium">
                  Status
                </th>

                <th className="whitespace-nowrap px-5 py-3 font-medium">
                  Created
                </th>
              </tr>
            </thead>

            <tbody className="divide-y divide-divider">
              {projects.map((project) => (
                <tr
                  key={project.id}
                  className="transition hover:bg-surface/60"
                >
                  <td className="px-5 py-4">
                    <div className="flex min-w-44 items-center gap-3">
                      <div className="rounded-xl bg-primary/10 p-2.5 text-primary">
                        <FolderKanban size={19} />
                      </div>

                      <div className="min-w-0">
                        <p className="max-w-52 truncate font-medium text-heading">
                          {project.title}
                        </p>

                        <p className="mt-1 text-xs text-muted">
                          @{project.owner.username}
                        </p>
                      </div>
                    </div>
                  </td>

                  <td className="px-4 py-4 text-xs text-muted">
                    {formatEnum(project.category)}
                  </td>

                  <td className="px-4 py-4">
                    <StatusBadge status={project.status} />
                  </td>

                  <td className="whitespace-nowrap px-5 py-4 text-xs text-muted">
                    {formatDate(project.createdAt)}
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