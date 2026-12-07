import { api, ApiError } from "./api.service";

import type {
  ApiResponse,
  RecentUser,
} from "../types/analytics";

import type {
  UserListQuery,
  UserListResult,
  UserSuspension,
  UserDetailsResult,
} from "../types/users";

function unwrap<T>(response: ApiResponse<T>): T {
  if (!response.success || response.data == null) {
    throw new ApiError(
      response.message || "Unable to retrieve user information.",
    );
  }

  return response.data;
}

export const usersService = {
  async getUsers(
    query: UserListQuery,
    signal?: AbortSignal,
  ): Promise<UserListResult> {
    const response = await api.get<
      ApiResponse<UserListResult>
    >("/admin/users", {
      params: query,
      signal,
    });

    return unwrap(response.data);
  },

  async getUser(
    userId: string,
    signal?: AbortSignal,
  ): Promise<RecentUser> {
    const response = await api.get<
      ApiResponse<{ user: RecentUser }>
    >(`/admin/users/${encodeURIComponent(userId)}`, {
      signal,
    });

    return unwrap(response.data).user;
  },

  async getSuspension(
    userId: string,
    signal?: AbortSignal,
  ): Promise<UserSuspension> {
    const response = await api.get<
      ApiResponse<{ user: UserSuspension }>
    >(
      `/admin/users/${encodeURIComponent(userId)}/suspension`,
      { signal },
    );

    return unwrap(response.data).user;
  },

  async getUserDetails(
    userId: string,
    signal?: AbortSignal,
  ): Promise<UserDetailsResult> {
    const [user, suspension] = await Promise.all([
      this.getUser(userId, signal),
      this.getSuspension(userId, signal),
    ]);

    return {
      user,
      suspension,
    };
  },

  async updateSuspension(
    userId: string,
    active: boolean,
    reason: string,
  ): Promise<UserSuspension> {
    const response = await api.patch<
      ApiResponse<{ user: UserSuspension }>
    >(
      `/admin/users/${encodeURIComponent(userId)}/suspension`,
      {
        active,
        reason: reason.trim(),
      },
    );

    return unwrap(response.data).user;
  },
};