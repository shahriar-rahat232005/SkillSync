import {
  useCallback,
  useState,
} from "react";

import {
  UsersRound,
  FolderKanban,
  Heart,
  MessageCircle,
  MessagesSquare,
  CalendarDays,
  Clock3,
  AlertCircle,
} from "lucide-react";

import type {
  AnalyticsPeriod,
} from "../../types/analytics";

import { useApiQuery } from "../../hooks/useApiQuery";

import {
  analyticsService,
} from "../../services/analytics.service";

import {
  formatDate,
  formatDateTime,
  formatEnum,
} from "../../utils/formatters";

import PageHeader from "../../components/ui/PageHeader";
import PageLoader from "../../components/ui/PageLoader";
import ErrorState from "../../components/ui/ErrorState";
import StatCard from "../../components/ui/StatCard";
import ChartCard from "../../components/ui/ChartCard";
import RefreshButton from "../../components/ui/RefreshButton";

import ActivityChart from "../../components/charts/ActivityChart";
import DistributionChart from "../../components/charts/DistributionChart";
import RatingChart from "../../components/charts/RatingChart";
import CategoryChart from "../../components/charts/CategoryChart";

const periods: AnalyticsPeriod[] = [
  7,
  14,
  30,
  60,
  90,
];

const projectColors: Record<string, string> = {
  OPEN: "#3157D5",
  IN_PROGRESS: "#D97706",
  COMPLETED: "#16A34A",
  CANCELLED: "#94A3B8",
};

const requestColors: Record<string, string> = {
  PENDING: "#D97706",
  ACCEPTED: "#16A34A",
  REJECTED: "#DC2626",
  CANCELLED: "#94A3B8",
  WITHDRAWN: "#64748B",
};

export default function AnalyticsPage() {
  const [days, setDays] =
    useState<AnalyticsPeriod>(30);

  const query = useCallback(
    (signal: AbortSignal) =>
      analyticsService.getAnalytics(days, signal),
    [days],
  );

  const {
    data,
    error,
    isLoading,
    isRefreshing,
    refresh,
  } = useApiQuery(query);

  const totals = data?.dailyActivity.reduce(
    (sum, day) => ({
      users: sum.users + day.users,
      projects: sum.projects + day.projects,
      likes: sum.likes + day.likes,
      comments: sum.comments + day.comments,
      messages: sum.messages + day.messages,
    }),
    {
      users: 0,
      projects: 0,
      likes: 0,
      comments: 0,
      messages: 0,
    },
  );

  const firstDate = data?.dailyActivity[0]?.date;

  const lastDate =
    data?.dailyActivity[
      data.dailyActivity.length - 1
    ]?.date;

  const periodChanging =
    data !== null && data.days !== days;

  return (
    <>
      <PageHeader
        title="Platform analytics"
        description="Analyze platform growth, engagement and collaboration trends."
        actions={
          <>
            <div className="flex items-center gap-2 rounded-xl border border-divider bg-white px-3 py-2.5">
              <CalendarDays
                size={17}
                className="text-muted"
              />

              <select
                aria-label="Analytics date range"
                value={days}
                onChange={(event) => {
                  const selected = Number(
                    event.target.value,
                  ) as AnalyticsPeriod;

                  if (periods.includes(selected)) {
                    setDays(selected);
                  }
                }}
                className="bg-transparent text-sm font-medium text-heading outline-none"
              >
                {periods.map((period) => (
                  <option
                    key={period}
                    value={period}
                  >
                    Last {period} days
                  </option>
                ))}
              </select>
            </div>

            <RefreshButton
              onClick={refresh}
              loading={isLoading || isRefreshing}
            />
          </>
        }
      />

      {isLoading && !data && (
        <PageLoader message="Loading platform analytics..." />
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
          className="mb-5 flex items-start gap-3 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-800"
        >
          <AlertCircle size={19} className="shrink-0" />

          <p>
            Unable to load the requested analytics.
            Previously loaded data is displayed.
            {" "}{error}
          </p>
        </div>
      )}

      {data && totals && (
        <>
          <div className="mb-6 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-divider bg-white p-4 text-xs text-muted">
            <div className="flex flex-wrap items-center gap-2">
              <CalendarDays size={16} />

              <span>
                {formatDate(firstDate)} –{" "}
                {formatDate(lastDate)}
              </span>

              <span className="rounded-md bg-surface px-2 py-1 font-medium">
                {data.timezone}
              </span>

              {periodChanging && !error && (
                <span role="status" className="text-primary">
                  Updating date range...
                </span>
              )}
            </div>

            <div className="flex items-center gap-2">
              <Clock3 size={15} />
              Updated: {formatDateTime(data.generatedAt)}
            </div>
          </div>

          <section className="grid gap-4 sm:grid-cols-2 xl:grid-cols-5">
            <StatCard
              title="New users"
              value={totals.users}
              icon={UsersRound}
              color="blue"
              description={`Last ${data.days} days`}
            />

            <StatCard
              title="New projects"
              value={totals.projects}
              icon={FolderKanban}
              color="green"
              description={`Last ${data.days} days`}
            />

            <StatCard
              title="Likes"
              value={totals.likes}
              icon={Heart}
              color="red"
              description={`Last ${data.days} days`}
            />

            <StatCard
              title="Comments"
              value={totals.comments}
              icon={MessageCircle}
              color="amber"
              description={`Last ${data.days} days`}
            />

            <StatCard
              title="Messages"
              value={totals.messages}
              icon={MessagesSquare}
              color="purple"
              description={`Last ${data.days} days`}
            />
          </section>

          <section className="mt-6 grid gap-5 xl:grid-cols-2">
            <ChartCard
              title="User and project growth"
              description={`Daily registrations and project creation during the last ${data.days} days (UTC)`}
            >
              <ActivityChart
                data={data.dailyActivity}
                mode="growth"
              />
            </ChartCard>

            <ChartCard
              title="Community engagement"
              description={`Daily likes, comments and messages during the last ${data.days} days (UTC)`}
            >
              <ActivityChart
                data={data.dailyActivity}
                mode="engagement"
              />
            </ChartCard>
          </section>

          <div className="mb-4 mt-8">
            <h2 className="text-lg font-semibold text-heading">
              Overall platform distributions
            </h2>

            <p className="mt-1.5 text-xs text-muted">
              These charts represent all existing platform
              records and are not restricted by the selected
              date range.
            </p>
          </div>

          <section className="grid gap-5 xl:grid-cols-2">
            <ChartCard
              title="Project categories"
              description="Distribution of projects by category"
            >
              <CategoryChart
                data={data.projectCategories}
              />
            </ChartCard>

            <ChartCard
              title="Project lifecycle"
              description="Current project status distribution"
            >
              <DistributionChart
                centerLabel="Projects"
                data={data.projectStatuses.map((item) => ({
                  name: formatEnum(item.status),
                  count: item.count,
                  color: projectColors[item.status],
                }))}
              />
            </ChartCard>

            <ChartCard
              title="Rating distribution"
              description="Number of submitted ratings by star score"
            >
              <RatingChart
                data={data.ratingDistribution}
              />
            </ChartCard>

            <ChartCard
              title="Join request outcomes"
              description="Current distribution of collaboration requests"
            >
              <DistributionChart
                centerLabel="Requests"
                data={data.joinRequestStatuses.map((item) => ({
                  name: formatEnum(item.status),
                  count: item.count,
                  color: requestColors[item.status],
                }))}
              />
            </ChartCard>
          </section>
        </>
      )}
    </>
  );
}