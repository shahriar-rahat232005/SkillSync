const configuredUrl = import.meta.env.VITE_API_BASE_URL?.trim();

export const API_BASE_URL = (
  configuredUrl || "http://localhost:3000/api"
).replace(/\/+$/, "");

export const API_TIMEOUT = 30000;

export const AUTH_TOKEN_KEY = "skillsync_admin_token";

export const AUTH_SESSION_ENDED_EVENT =
  "skillsync:admin-session-ended";