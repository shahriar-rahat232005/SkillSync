import type { RecentUser } from "./analytics";

export type UserRole = "USER" | "ADMIN";

export type VerificationFilter =
  | ""
  | "verified"
  | "unverified";

export type SortOrder = "newest" | "oldest";

export interface Pagination {
  page: number;
  limit: number;
  total: number;
  totalPages: number;
  hasNextPage: boolean;
  hasPreviousPage: boolean;
}

export interface UserListQuery {
  page: number;
  limit: number;
  search?: string;
  role?: UserRole;
  verification?: Exclude<VerificationFilter, "">;
  sort: SortOrder;
}

export interface UserListResult {
  users: RecentUser[];
  pagination: Pagination;
}

export interface UserSuspension {
  id: string;
  fullName: string;
  username: string;
  role: UserRole;
  isSuspended: boolean;
  suspensionReason: string | null;
  suspendedAt: string | null;
  updatedAt: string;
}

export interface UserDetailsResult {
  user: RecentUser;
  suspension: UserSuspension;
}