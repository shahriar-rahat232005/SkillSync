import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";

import type { ReactNode } from "react";

import { AuthContext } from "./auth-context";
import { AUTH_SESSION_ENDED_EVENT } from "../config/api";
import { authService } from "../services/auth.service";
import { tokenService } from "../services/token.service";
import { ApiError } from "../services/api.service";

import type {
  AdminUser,
  AuthContextValue,
  LoginCredentials,
} from "../types/auth";

interface AuthProviderProps {
  children: ReactNode;
}

export function AuthProvider({
  children,
}: AuthProviderProps) {
  const [user, setUser] =
    useState<AdminUser | null>(null);

  const [isLoading, setIsLoading] =
    useState(true);

  const [
    initializationError,
    setInitializationError,
  ] = useState<string | null>(null);

  const operation = useRef({ version: 0 });

  const logout = useCallback(() => {
    operation.current.version++;

    authService.logout();

    setUser(null);
    setInitializationError(null);
    setIsLoading(false);
  }, []);

  const restoreSession = useCallback(
    async (): Promise<void> => {
      const version = ++operation.current.version;
      const token = tokenService.get();

      setInitializationError(null);
      setIsLoading(true);

      if (!token) {
        setUser(null);
        setIsLoading(false);
        return;
      }

      try {
        const admin =
          await authService.getCurrentAdmin();

        if (
          version !== operation.current.version ||
          tokenService.get() !== token
        ) {
          return;
        }

        setUser(admin);
      } catch (error) {
        if (
          version !== operation.current.version
        ) {
          return;
        }

        setUser(null);

        if (
          error instanceof ApiError &&
          (
            error.statusCode === 401 ||
            error.statusCode === 403
          )
        ) {
          tokenService.clear();
        } else {
          setInitializationError(
            error instanceof Error
              ? error.message
              : "Unable to restore your session.",
          );
        }
      } finally {
        if (
          version === operation.current.version
        ) {
          setIsLoading(false);
        }
      }
    },
    [],
  );

  const login = useCallback(
    async (
      credentials: LoginCredentials,
    ): Promise<void> => {
      const version = ++operation.current.version;

      setInitializationError(null);
      setUser(null);

      const session =
        await authService.login(credentials);

      if (
        version !== operation.current.version ||
        tokenService.get() !== session.token
      ) {
        if (
          tokenService.get() === session.token
        ) {
          tokenService.clear();
        }

        throw new Error(
          "The authentication request was cancelled.",
        );
      }

      setUser(session.user);
    },
    [],
  );

  useEffect(() => {
    const currentOperation = operation.current;

    const handleSessionEnded = () => {
      logout();
    };

    window.addEventListener(
      AUTH_SESSION_ENDED_EVENT,
      handleSessionEnded,
    );

    const timer = window.setTimeout(() => {
      void restoreSession();
    }, 0);

    return () => {
      window.clearTimeout(timer);

      currentOperation.version++;

      window.removeEventListener(
        AUTH_SESSION_ENDED_EVENT,
        handleSessionEnded,
      );
    };
  }, [logout, restoreSession]);

  const value = useMemo<AuthContextValue>(
    () => ({
      user,
      isAuthenticated: user !== null,
      isLoading,
      initializationError,
      login,
      logout,
      restoreSession,
    }),
    [
      user,
      isLoading,
      initializationError,
      login,
      logout,
      restoreSession,
    ],
  );

  return (
    <AuthContext.Provider value={value}>
      {children}
    </AuthContext.Provider>
  );
}