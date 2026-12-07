import { api, ApiError } from "./api.service";

import type {
  ApiResponse,
  DashboardData,
  AnalyticsData,
  AnalyticsPeriod,
  ReportSummary,
  DashboardOverview,
} from "../types/analytics";

function unwrap<T>(response: ApiResponse<T>): T {
  if (!response.success || response.data == null) {
    throw new ApiError(
      response.message || "Unable to retrieve platform data.",
    );
  }

  return response.data;
}

export const analyticsService = {
  async getDashboard(
    signal?: AbortSignal,
  ): Promise<DashboardData> {
    const response = await api.get<ApiResponse<DashboardData>>(
      "/admin/dashboard",
      { signal },
    );

    return unwrap(response.data);
  },

  async getAnalytics(
    days: AnalyticsPeriod = 30,
    signal?: AbortSignal,
  ): Promise<AnalyticsData> {
    const response = await api.get<ApiResponse<AnalyticsData>>(
      "/admin/analytics",
      {
        params: { days },
        signal,
      },
    );

    return unwrap(response.data);
  },

  async getReportSummary(
    signal?: AbortSignal,
  ): Promise<ReportSummary> {
    const response = await api.get<ApiResponse<ReportSummary>>(
      "/admin/reports/summary",
      { signal },
    );

    return unwrap(response.data);
  },

  async getOverview(
    signal?: AbortSignal,
  ): Promise<DashboardOverview> {
    const [dashboard, analytics, reports] =
      await Promise.all([
        this.getDashboard(signal),
        this.getAnalytics(30, signal),
        this.getReportSummary(signal),
      ]);

    return {
      dashboard,
      analytics,
      reports,
    };
  },
};