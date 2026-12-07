import { api, ApiError } from "./api.service";
import { tokenService } from "./token.service";

import type {
  AdminUser,
  AuthSession,
  LoginCredentials,
} from "../types/auth";

interface LoginResponse {
  success: boolean;
  message?: string;
  token?: string;
  data?: {
    token?: string;
    user?: unknown;
  };
}

interface AdminMeResponse {
  success: boolean;
  message?: string;
  data?: {
    user?: unknown;
    admin?: unknown;
    id?: string;
    role?: string;
  };
}

function validateAdmin(value: unknown): AdminUser {
  if (
    typeof value !== "object" ||
    value === null
  ) {
    throw new ApiError(
      "Invalid administrator profile received.",
      500,
    );
  }

  const user = value as Record<string, unknown>;

  if (user.role !== "ADMIN") {
    throw new ApiError(
      "Administrator access is required.",
      403,
      "ADMIN_ACCESS_REQUIRED",
    );
  }

  if (user.isEmailVerified !== true) {
    throw new ApiError(
      "Your email address must be verified.",
      403,
      "EMAIL_VERIFICATION_REQUIRED",
    );
  }

  if (
    typeof user.id !== "string" ||
    typeof user.fullName !== "string" ||
    typeof user.username !== "string" ||
    typeof user.email !== "string"
  ) {
    throw new ApiError(
      "Administrator profile is incomplete.",
      500,
    );
  }

  return user as unknown as AdminUser;
}

export const authService = {
  async getCurrentAdmin(): Promise<AdminUser> {
    const response = await api.get<AdminMeResponse>(
      "/admin/me",
    );

    if (!response.data.success) {
      throw new ApiError(
        response.data.message ||
          "Unable to verify administrator access.",
      );
    }

    const data = response.data.data;

    const user =
      data?.user ??
      data?.admin ??
      data;

    return validateAdmin(user);
  },

  async login(
    credentials: LoginCredentials,
  ): Promise<AuthSession> {
    tokenService.clear();

    const response = await api.post<LoginResponse>(
      "/auth/login",
      {
        identifier: credentials.identifier.trim(),
        password: credentials.password,
      },
    );

    const result = response.data;

    const token =
      result.data?.token ??
      result.token;

    if (
      !result.success ||
      typeof token !== "string" ||
      !token.trim()
    ) {
      throw new ApiError(
        result.message ||
          "Authentication failed.",
        401,
      );
    }

    tokenService.set(token);

    try {
      // The backend independently verifies the ADMIN role.
      const user = await this.getCurrentAdmin();

      return {
        token,
        user,
      };
    } catch (error) {
      tokenService.clear();
      throw error;
    }
  },

  logout(): void {
    tokenService.clear();
  },
};