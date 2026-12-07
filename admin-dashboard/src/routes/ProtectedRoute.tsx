import {
  Navigate,
  Outlet,
  useLocation,
} from "react-router-dom";

import {
  AlertCircle,
  RefreshCw,
  LogOut,
} from "lucide-react";

import { useAuth } from "../hooks/useAuth";

import LoadingScreen from
  "../components/ui/LoadingScreen";

export default function ProtectedRoute() {
  const location = useLocation();

  const {
    user,
    isLoading,
    isAuthenticated,
    initializationError,
    restoreSession,
    logout,
  } = useAuth();

  if (isLoading) {
    return <LoadingScreen />;
  }

  if (initializationError) {
    return (
      <main className="flex min-h-screen items-center justify-center bg-surface p-6">
        <div className="w-full max-w-md rounded-2xl border border-divider bg-white p-8 text-center shadow-sm">
          <AlertCircle
            className="mx-auto mb-4 text-danger"
            size={42}
          />

          <h1 className="text-xl font-bold text-heading">
            Unable to verify your session
          </h1>

          <p className="mt-3 text-sm text-muted">
            {initializationError}
          </p>

          <button
            type="button"
            onClick={() => void restoreSession()}
            className="mt-6 flex w-full items-center justify-center gap-2 rounded-xl bg-primary px-4 py-3 font-medium text-white hover:bg-primary-dark"
          >
            <RefreshCw size={18} />
            Retry
          </button>

          <button
            type="button"
            onClick={logout}
            className="mt-3 flex w-full items-center justify-center gap-2 rounded-xl border border-divider px-4 py-3 text-muted"
          >
            <LogOut size={18} />
            Return to login
          </button>
        </div>
      </main>
    );
  }

  if (
    !isAuthenticated ||
    user?.role !== "ADMIN"
  ) {
    return (
      <Navigate
        to="/login"
        replace
        state={{
          from: location.pathname,
        }}
      />
    );
  }

  return <Outlet />;
}