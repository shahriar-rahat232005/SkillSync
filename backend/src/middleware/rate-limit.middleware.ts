import { createHash } from "node:crypto";

import type { RequestHandler } from "express";

import type {
  AuthenticatedRequest,
} from "./auth.middleware";

// Supported rate limiting key types.
type RateLimitKeyType =
  | "ip"
  | "user"
  | "identifier"
  | "email";

interface RateLimitOptions {
  windowMs: number;
  maxRequests: number;
  message?: string;
  keyType?: RateLimitKeyType;
}

interface RateLimitEntry {
  count: number;
  resetAt: number;
}

// Retrieve the client's IP address.
function getClientIp(
  req: AuthenticatedRequest,
): string {
  return (
    req.ip ??
    req.socket.remoteAddress ??
    "unknown"
  );
}

// Normalize a public authentication identifier.
function normalizeIdentifier(
  value: unknown,
): string | null {
  if (typeof value !== "string") {
    return null;
  }

  const normalized = value.trim().toLowerCase();

  if (
    normalized.length === 0 ||
    normalized.length > 191
  ) {
    return null;
  }

  return normalized;
}

// Avoid storing raw email addresses and usernames
// in the rate limiting map.
function hashIdentifier(
  identifier: string,
): string {
  return createHash("sha256")
    .update(identifier)
    .digest("hex");
}

// Create reusable rate limiting middleware.
export function createRateLimiter(
  options: RateLimitOptions,
): RequestHandler {
  const {
    windowMs,
    maxRequests,
    message = "Too many requests. Please try again later.",
    keyType = "ip",
  } = options;

  // Validate the rate limiting configuration.
  if (
    !Number.isSafeInteger(windowMs) ||
    windowMs <= 0 ||
    windowMs > 2147483647 ||
    !Number.isSafeInteger(maxRequests) ||
    maxRequests <= 0 ||
    ![
      "ip",
      "user",
      "identifier",
      "email",
    ].includes(keyType)
  ) {
    throw new Error(
      "Invalid rate limiter configuration",
    );
  }

  const requests = new Map<
    string,
    RateLimitEntry
  >();

  const maxTrackedClients = 10000;

  // Remove expired rate limiting entries.
  function cleanupExpiredEntries(
    now: number,
  ): void {
    for (const [key, entry] of requests) {
      if (entry.resetAt <= now) {
        requests.delete(key);
      }
    }
  }

  // Automatically remove expired entries.
  const cleanupTimer = setInterval(() => {
    cleanupExpiredEntries(Date.now());
  }, windowMs);

  cleanupTimer.unref();

  return (
    req: AuthenticatedRequest,
    res,
    next,
  ) => {
    let key: string;

    // Determine the rate limiting key.
    switch (keyType) {
      case "user": {
        if (!req.userId) {
          res.setHeader(
            "Cache-Control",
            "no-store",
          );

          res.status(401).json({
            success: false,
            message:
              "Authentication is required",
          });

          return;
        }

        key = `user:${req.userId}`;
        break;
      }

      case "identifier":
      case "email": {
        const rawIdentifier =
          keyType === "identifier"
            ? req.body?.identifier
            : req.body?.email;

        const identifier =
          normalizeIdentifier(rawIdentifier);

        if (!identifier) {
          // Let the route validate malformed input.
          // The IP-based limiter must run first.
          next();
          return;
        }

        key =
          `${keyType}:` +
          hashIdentifier(identifier);

        break;
      }

      case "ip":
      default: {
        key = `ip:${getClientIp(req)}`;
        break;
      }
    }

    const now = Date.now();

    let entry = requests.get(key);

    // Remove an expired entry.
    if (entry && entry.resetAt <= now) {
      requests.delete(key);
      entry = undefined;
    }

    // Start a new rate limiting window.
    if (!entry) {
      // Remove expired entries before
      // rejecting new clients.
      if (
        requests.size >= maxTrackedClients
      ) {
        cleanupExpiredEntries(now);
      }

      // Prevent unlimited memory growth.
      if (
        requests.size >= maxTrackedClients
      ) {
        const retryAfter = Math.ceil(
          windowMs / 1000,
        );

        res.setHeader(
          "Cache-Control",
          "no-store",
        );

        res.setHeader(
          "Retry-After",
          retryAfter,
        );

        res.status(429).json({
          success: false,
          message,
        });

        return;
      }

      entry = {
        count: 0,
        resetAt: now + windowMs,
      };

      requests.set(key, entry);
    }

    const retryAfter = Math.max(
      1,
      Math.ceil(
        (entry.resetAt - now) / 1000,
      ),
    );

    // Reject requests that exceed the limit.
    if (entry.count >= maxRequests) {
      res.setHeader(
        "Cache-Control",
        "no-store",
      );

      res.setHeader(
        "Retry-After",
        retryAfter,
      );

      res.status(429).json({
        success: false,
        message,
      });

      return;
    }

    // Count the current request.
    entry.count += 1;

    next();
  };
}