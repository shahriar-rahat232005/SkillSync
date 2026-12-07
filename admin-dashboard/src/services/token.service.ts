import { AUTH_TOKEN_KEY } from "../config/api";

export const tokenService = {
  get(): string | null {
    try {
      return sessionStorage.getItem(AUTH_TOKEN_KEY);
    } catch {
      return null;
    }
  },

  set(token: string): void {
    if (!token.trim()) {
      throw new Error("Invalid authentication token.");
    }

    sessionStorage.setItem(AUTH_TOKEN_KEY, token);
  },

  clear(): void {
    sessionStorage.removeItem(AUTH_TOKEN_KEY);
  },
};