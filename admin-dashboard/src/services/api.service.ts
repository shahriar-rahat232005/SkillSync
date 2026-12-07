import axios from "axios";

import {
  API_BASE_URL,
  API_TIMEOUT,
  AUTH_SESSION_ENDED_EVENT,
} from "../config/api";

import { tokenService } from "./token.service";

interface ApiErrorResponse {
  success?: boolean;
  message?: string;
  code?: string;
}

export class ApiError extends Error {
  readonly statusCode: number;
  readonly code?: string;

  constructor(
    message: string,
    statusCode = 0,
    code?: string,
  ) {
    super(message);

    this.name = "ApiError";
    this.statusCode = statusCode;
    this.code = code;
  }
}

export const api = axios.create({
  baseURL: API_BASE_URL,
  timeout: API_TIMEOUT,
  headers: {
    "Content-Type": "application/json",
    Accept: "application/json",
  },
});

api.interceptors.request.use((config) => {
  const token = tokenService.get();

  if (token) {
    config.headers.set(
      "Authorization",
      `Bearer ${token}`,
    );
  }

  return config;
});

api.interceptors.response.use(
  (response) => response,

  (error: unknown) => {
    if (!axios.isAxiosError<ApiErrorResponse>(error)) {
      return Promise.reject(
        new ApiError("An unexpected error occurred."),
      );
    }

    const statusCode = error.response?.status ?? 0;
    const data = error.response?.data;
    const code = data?.code;

    const message =
      data?.message ||
      (statusCode === 0
        ? "Unable to connect to the server. Please try again."
        : "The request could not be completed.");

    const requestUrl = error.config?.url ?? "";

    const isLoginRequest =
      requestUrl.endsWith("/auth/login");

    const requestAuthorization =
      error.config?.headers?.get("Authorization");

    const currentToken = tokenService.get();

    const belongsToCurrentSession =
      currentToken !== null &&
      requestAuthorization === `Bearer ${currentToken}`;

    const shouldEndSession =
      statusCode === 401 ||
      (
        statusCode === 403 &&
        [
          "ADMIN_ACCESS_REQUIRED",
          "ACCOUNT_SUSPENDED",
          "EMAIL_VERIFICATION_REQUIRED",
        ].includes(code ?? "")
      );

    if (
      !isLoginRequest &&
      belongsToCurrentSession &&
      shouldEndSession
    ) {
      tokenService.clear();

      window.dispatchEvent(
        new CustomEvent(
          AUTH_SESSION_ENDED_EVENT,
          {
            detail: {
              code,
              message,
            },
          },
        ),
      );
    }

    return Promise.reject(
      new ApiError(
        message,
        statusCode,
        code,
      ),
    );
  },
);