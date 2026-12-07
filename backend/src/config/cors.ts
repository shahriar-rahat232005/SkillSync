import "dotenv/config";

import type { CorsOptions } from "cors";

const isProduction =
  process.env.NODE_ENV === "production";

const localOriginPattern =
  /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;

const allowedOrigins = new Set(
  (process.env.CORS_ORIGINS ?? "")
    .split(",")
    .map((origin) => origin.trim())
    .filter(Boolean)
    .map((origin) => {
      const parsed = new URL(origin);

      if (
        isProduction &&
        parsed.protocol !== "https:"
      ) {
        throw new Error(
          "Production CORS origins must use HTTPS.",
        );
      }

      if (
        parsed.username ||
        parsed.password ||
        parsed.search ||
        parsed.hash ||
        parsed.pathname !== "/"
      ) {
        throw new Error(
          "CORS_ORIGINS must contain origins without paths or credentials.",
        );
      }

      return parsed.origin;
    }),
);

export function isAllowedOrigin(
  origin: string | undefined,
): boolean {
  // Native Android applications and server-side
  // requests may not provide an Origin header.
  if (!origin) {
    return true;
  }

  if (allowedOrigins.has(origin)) {
    return true;
  }

  if (
    !isProduction &&
    localOriginPattern.test(origin)
  ) {
    return true;
  }

  return false;
}

export const corsOptions: CorsOptions = {
  origin(origin, callback) {
    callback(
      null,
      isAllowedOrigin(origin),
    );
  },

  methods: [
    "GET",
    "POST",
    "PUT",
    "PATCH",
    "DELETE",
    "OPTIONS",
  ],

  allowedHeaders: [
    "Content-Type",
    "Authorization",
    "Apollo-Require-Preflight",
    "X-Apollo-Operation-Name",
  ],

  credentials: true,

  maxAge: 600,
};