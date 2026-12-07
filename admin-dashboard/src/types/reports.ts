import type { Pagination, SortOrder } from "./users";

export type ReportTargetType = "USER" | "PROJECT";

export type ReportStatus =
  | "PENDING"
  | "UNDER_REVIEW"
  | "RESOLVED"
  | "DISMISSED";

export type ReportReason =
  | "SPAM"
  | "HARASSMENT"
  | "INAPPROPRIATE_CONTENT"
  | "FRAUD"
  | "IMPERSONATION"
  | "MISLEADING_INFORMATION"
  | "OTHER";

export type ReviewStatus = Exclude<
  ReportStatus,
  "PENDING"
>;

export interface ReportUser {
  id: string;
  fullName: string;
  username: string;
  profileImageUrl?: string | null;
}

export interface AdminReport {
  id: string;
  targetType: ReportTargetType;
  targetId: string;
  targetLabel: string;
  reason: ReportReason;
  description: string | null;
  status: ReportStatus;

  reporterId: string | null;
  reporter: ReportUser | null;

  reportedUserId: string | null;
  reportedUser:
    | (ReportUser & {
        role: "USER" | "ADMIN";
        isSuspended: boolean;
      })
    | null;

  reportedProjectId: string | null;
  reportedProject: {
    id: string;
    title: string;
    category: string;
    status: string;
    isHidden: boolean;
    owner: ReportUser;
  } | null;

  reviewedById: string | null;
  reviewedBy: ReportUser | null;

  reviewNote: string | null;
  reviewedAt: string | null;
  resolvedAt: string | null;

  createdAt: string;
  updatedAt: string;
}

export interface ReportListQuery {
  page: number;
  limit: number;
  search?: string;
  status?: ReportStatus;
  targetType?: ReportTargetType;
  reason?: ReportReason;
  sort: SortOrder;
}

export interface ReportListResult {
  reports: AdminReport[];
  pagination: Pagination;
}

export interface ReportSummary {
  totalReports: number;
  pendingReports: number;
  underReviewReports: number;
  resolvedReports: number;
  dismissedReports: number;
  activeReports: number;
  totalBlocks: number;
}

export type ModerationAction =
  | "SUSPEND_USER"
  | "RESTORE_USER"
  | "HIDE_PROJECT"
  | "RESTORE_PROJECT"
  | "RESOLVE_REPORT"
  | "DISMISS_REPORT";

export interface ModerationLog {
  id: string;
  action: ModerationAction;
  targetId: string;
  reason: string;
  adminId: string;
  admin: ReportUser | null;
  createdAt: string;
}

export interface ModerationLogResult {
  logs: ModerationLog[];
  pagination: Pagination;
}

export const REPORT_REASONS: Record<
  ReportReason,
  string
> = {
  SPAM: "Spam",
  HARASSMENT: "Harassment",
  INAPPROPRIATE_CONTENT: "Inappropriate content",
  FRAUD: "Fraud",
  IMPERSONATION: "Impersonation",
  MISLEADING_INFORMATION: "Misleading information",
  OTHER: "Other",
};

export const REPORT_STATUSES: Record<
  ReportStatus,
  string
> = {
  PENDING: "Pending",
  UNDER_REVIEW: "Under review",
  RESOLVED: "Resolved",
  DISMISSED: "Dismissed",
};

export const MODERATION_ACTIONS: Record<
  ModerationAction,
  string
> = {
  SUSPEND_USER: "User suspended",
  RESTORE_USER: "User restored",
  HIDE_PROJECT: "Project hidden",
  RESTORE_PROJECT: "Project restored",
  RESOLVE_REPORT: "Report resolved",
  DISMISS_REPORT: "Report dismissed",
};