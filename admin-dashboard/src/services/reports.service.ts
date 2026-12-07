import { api, ApiError } from "./api.service";

import type { ApiResponse } from "../types/analytics";

import type {
  AdminReport,
  ReportListQuery,
  ReportListResult,
  ReportSummary,
  ReviewStatus,
  ModerationLogResult,
} from "../types/reports";

function unwrap<T>(response: ApiResponse<T>): T {
  if (!response.success || response.data == null) {
    throw new ApiError(
      response.message ||
        "Unable to retrieve moderation information.",
    );
  }

  return response.data;
}

export const reportsService = {
  async getReports(
    query: ReportListQuery,
    signal?: AbortSignal,
  ): Promise<ReportListResult> {
    const response = await api.get<
      ApiResponse<ReportListResult>
    >("/admin/reports", {
      params: query,
      signal,
    });

    return unwrap(response.data);
  },

  async getSummary(
    signal?: AbortSignal,
  ): Promise<ReportSummary> {
    const response = await api.get<
      ApiResponse<ReportSummary>
    >("/admin/reports/summary", {
      signal,
    });

    return unwrap(response.data);
  },

  async getReport(
    reportId: string,
    signal?: AbortSignal,
  ): Promise<AdminReport> {
    const response = await api.get<
      ApiResponse<{ report: AdminReport }>
    >(
      `/admin/reports/${encodeURIComponent(reportId)}`,
      { signal },
    );

    return unwrap(response.data).report;
  },

  async reviewReport(
    reportId: string,
    status: ReviewStatus,
    reviewNote?: string,
  ): Promise<AdminReport> {
    const note = reviewNote?.trim();

    const response = await api.patch<
      ApiResponse<{ report: AdminReport }>
    >(
      `/admin/reports/${encodeURIComponent(reportId)}/status`,
      {
        status,
        ...(note ? { reviewNote: note } : {}),
      },
    );

    return unwrap(response.data).report;
  },

  async getModerationLogs(
    page = 1,
    limit = 10,
    signal?: AbortSignal,
  ): Promise<ModerationLogResult> {
    const response = await api.get<
      ApiResponse<ModerationLogResult>
    >("/admin/moderation-logs", {
      params: {
        page,
        limit,
      },
      signal,
    });

    return unwrap(response.data);
  },
};