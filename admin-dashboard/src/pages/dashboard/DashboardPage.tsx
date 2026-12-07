import { useCallback } from "react";

import { Link } from "react-router-dom";

import {
  UsersRound,
  FolderKanban,
  Flag,
  ChartNoAxesCombined,
  ArrowUpRight,
  ShieldCheck,
  Activity,
  Heart,
  MessageCircle,
  MessagesSquare,
  Star,
  UserRoundPlus,
  AlertCircle,
  Clock3,
} from "lucide-react";

import { useAuth } from "../../hooks/useAuth";
import { useApiQuery } from "../../hooks/useApiQuery";

import { analyticsService } from "../../services/analytics.service";

import {
  formatDateTime,
  formatNumber,
  formatPercentage,
} from "../../utils/formatters";

import PageHeader from "../../components/ui/PageHeader";
import PageLoader from "../../components/ui/PageLoader";
import ErrorState from "../../components/ui/ErrorState";
import StatCard from "../../components/ui/StatCard";
import ChartCard from "../../components/ui/ChartCard";
import RefreshButton from "../../components/ui/RefreshButton";
import RecentUsersTable from "../../components/ui/RecentUsersTable";
import RecentProjectsTable from "../../components/ui/RecentProjectsTable";

import ActivityChart from "../../components/charts/ActivityChart";
import DistributionChart from "../../components/charts/DistributionChart";

const shortcuts = [
  {
    title: "User management",
    path: "/users",
    icon: UsersRound,
  },
  {
    title: "Project management",
    path: "/projects",
    icon: FolderKanban,
  },
  {
    title: "Reports",
    path: "/reports",
    icon: Flag,
  },
  {
    title: "Analytics",
    path: "/analytics",
    icon: ChartNoAxesCombined,
  },
];

export default function DashboardPage() {
  const { user } = useAuth();

  const query = useCallback(
    (signal: AbortSignal) =>
      analyticsService.getOverview(signal),
    [],
  );

  const {
    data,
    error,
    isLoading,
    isRefreshing,
    refresh,
  } = useApiQuery(query);

  return (
    <>
      <PageHeader
        title="Dashboard overview"
        description="Monitor and manage the SkillSync platform."
        actions={
          <RefreshButton
            onClick={refresh}
            loading={isLoading || isRefreshing}
          />
        }
      />

      <section className="relative overflow-hidden rounded-2xl bg-heading p-6 text-white sm:p-8">
        <div
          aria-hidden="true"
          className="absolute -right-16 -top-24 h-64 w-64 rounded-full bg-primary/25 blur-3xl"
        />

        <div className="relative">
          <div className="mb-4 inline-flex items-center gap-2 rounded-full bg-white/10 px-3 py-1.5 text-xs text-slate-300">
            <ShieldCheck
              size={16}
              className="text-emerald-400"
            />
            Verified administrator
          </div>

          <h2 className="text-2xl font-bold sm:text-3xl">
            Welcome, {user?.fullName}
          </h2>

          <p className="mt-3 max-w-xl text-sm leading-relaxed text-slate-400">
            Track platform growth, manage collaboration
            projects and maintain a safe SkillSync community.
          </p>
        </div>
      </section>

      {isLoading && !data && (
        <div className="mt-6">
          <PageLoader message="Loading platform statistics..." />
        </div>
      )}

      {error && !data && (
        <div className="mt-6">
          <ErrorState
            message={error}
            onRetry={refresh}
          />
        </div>
      )}

      {error && data && (
        <div
          role="alert"
          className="mt-6 flex items-start gap-3 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-800"
        >
          <AlertCircle size={19} className="shrink-0" />

          <p>
            Refresh failed. Previously loaded data is displayed.
            {" "}{error}
          </p>
        </div>
      )}

      {data && (
        <>
          <div className="mt-6 flex items-center gap-2 text-xs text-muted">
            <Clock3 size={15} />
            Last updated:{" "}
            {formatDateTime(data.dashboard.generatedAt)}
          </div>

          <section className="mt-4 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            <StatCard
              title="Total users"
              value={data.dashboard.statistics.totalUsers}
              icon={UsersRound}
              color="blue"
              description={`${formatNumber(
                data.dashboard.statistics.newUsersLast30Days,
              )} registered in the last 30 days`}
            />

            <StatCard
              title="Total projects"
              value={data.dashboard.statistics.totalProjects}
              icon={FolderKanban}
              color="purple"
              delay={0.05}
              description={`${formatNumber(
                data.dashboard.statistics.newProjectsLast30Days,
              )} created in the last 30 days`}
            />

            <StatCard
              title="Active projects"
              value={data.dashboard.statistics.activeProjects}
              icon={Activity}
              color="green"
              delay={0.1}
              description="Open and in-progress projects"
            />

            <StatCard
              title="Pending reports"
              value={data.reports.pendingReports}
              icon={Flag}
              color="amber"
              delay={0.15}
              description={`${formatNumber(
                data.reports.underReviewReports,
              )} additional reports under review`}
            />
          </section>

          <section className="mt-6 grid gap-5 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
            <ChartCard
              title="Platform growth"
              description="Daily user registrations and project creation — last 30 days (UTC)"
              actions={
                <Link
                  to="/analytics"
                  className="text-xs font-semibold text-primary hover:underline"
                >
                  Full analytics
                </Link>
              }
            >
              <ActivityChart
                data={data.analytics.dailyActivity}
                mode="growth"
              />
            </ChartCard>

            <ChartCard
              title="Project status"
              description="Current lifecycle distribution"
            >
              <DistributionChart
                centerLabel="Projects"
                data={[
                  {
                    name: "Open",
                    count: data.dashboard.statistics.openProjects,
                    color: "#3157D5",
                  },
                  {
                    name: "In progress",
                    count: data.dashboard.statistics.inProgressProjects,
                    color: "#D97706",
                  },
                  {
                    name: "Completed",
                    count: data.dashboard.statistics.completedProjects,
                    color: "#16A34A",
                  },
                  {
                    name: "Cancelled",
                    count: data.dashboard.statistics.cancelledProjects,
                    color: "#94A3B8",
                  },
                ]}
              />
            </ChartCard>
          </section>

          <section className="mt-7">
            <h2 className="mb-4 text-lg font-semibold text-heading">
              Community engagement
            </h2>

            <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
              <StatCard
                title="Total likes"
                value={data.dashboard.statistics.totalLikes}
                icon={Heart}
                color="red"
              />

              <StatCard
                title="Total comments"
                value={data.dashboard.statistics.totalComments}
                icon={MessageCircle}
                color="blue"
              />

              <StatCard
                title="Private messages"
                value={data.dashboard.statistics.totalMessages}
                icon={MessagesSquare}
                color="purple"
              />

              <StatCard
                title="Average rating"
                value={
                  data.dashboard.statistics.averageRating === null
                    ? "N/A"
                    : `${data.dashboard.statistics.averageRating.toFixed(2)} / 5`
                }
                icon={Star}
                color="amber"
                description={`${formatNumber(
                  data.dashboard.statistics.totalRatings,
                )} submitted ratings`}
              />
            </div>
          </section>

          <section className="mt-6 grid gap-5 lg:grid-cols-2">
            <ChartCard
              title="Account verification"
              description="Email verification across registered accounts"
            >
              <DistributionChart
                centerLabel="Users"
                data={[
                  {
                    name: "Verified",
                    count: data.dashboard.statistics.verifiedUsers,
                    color: "#16A34A",
                  },
                  {
                    name: "Unverified",
                    count: data.dashboard.statistics.unverifiedUsers,
                    color: "#D97706",
                  },
                ]}
              />

              <p className="mt-5 border-t border-divider pt-4 text-center text-sm text-muted">
                {formatPercentage(
                  data.dashboard.statistics.verifiedUsers,
                  data.dashboard.statistics.totalUsers,
                )}{" "}
                of registered accounts are email verified.
              </p>
            </ChartCard>

            <ChartCard
              title="Collaboration and safety"
              description="Current requests and moderation workload"
            >
              <div className="divide-y divide-divider">
                {[
                  {
                    label: "Total join requests",
                    value: data.dashboard.statistics.totalJoinRequests,
                    icon: UserRoundPlus,
                  },
                  {
                    label: "Pending join requests",
                    value: data.dashboard.statistics.pendingJoinRequests,
                    icon: Clock3,
                  },
                  {
                    label: "Accepted join requests",
                    value: data.dashboard.statistics.acceptedJoinRequests,
                    icon: ShieldCheck,
                  },
                  {
                    label: "Active reports",
                    value: data.reports.activeReports,
                    icon: Flag,
                  },
                  {
                    label: "User blocking relationships",
                    value: data.reports.totalBlocks,
                    icon: UsersRound,
                  },
                ].map((item) => {
                  const Icon = item.icon;

                  return (
                    <div
                      key={item.label}
                      className="flex items-center justify-between gap-4 py-4"
                    >
                      <div className="flex items-center gap-3 text-sm text-muted">
                        <Icon
                          size={19}
                          className="shrink-0 text-primary"
                        />

                        {item.label}
                      </div>

                      <span className="font-bold text-heading">
                        {formatNumber(item.value)}
                      </span>
                    </div>
                  );
                })}
              </div>
            </ChartCard>
          </section>

          <section className="mt-6 grid gap-5 2xl:grid-cols-2">
            <RecentUsersTable
              users={data.dashboard.recentUsers}
            />

            <RecentProjectsTable
              projects={data.dashboard.recentProjects}
            />
          </section>
        </>
      )}

      <section className="mt-7">
        <h2 className="mb-4 text-lg font-semibold text-heading">
          Quick access
        </h2>

        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
          {shortcuts.map((item) => {
            const Icon = item.icon;

            return (
              <Link
                key={item.path}
                to={item.path}
                className="group flex items-center gap-3 rounded-2xl border border-divider bg-white p-4 shadow-sm transition hover:border-primary/30"
              >
                <div className="rounded-xl bg-primary/10 p-3 text-primary">
                  <Icon size={21} />
                </div>

                <span className="flex-1 text-sm font-semibold text-heading">
                  {item.title}
                </span>

                <ArrowUpRight
                  size={17}
                  className="shrink-0 text-muted group-hover:text-primary"
                />
              </Link>
            );
          })}
        </div>
      </section>
    </>
  );
}