import {
  AlertCircle,
  RefreshCw,
} from "lucide-react";

interface ErrorStateProps {
  title?: string;
  message: string;
  onRetry?: () => void;
}

export default function ErrorState({
  title = "Something went wrong",
  message,
  onRetry,
}: ErrorStateProps) {
  return (
    <div
      role="alert"
      className="flex flex-col items-center justify-center rounded-2xl border border-divider bg-white px-6 py-14 text-center"
    >
      <div className="mb-5 rounded-2xl bg-red-50 p-4 text-danger">
        <AlertCircle size={32} />
      </div>

      <h2 className="text-lg font-semibold text-heading">
        {title}
      </h2>

      <p className="mt-2 max-w-md text-sm leading-relaxed text-muted">
        {message}
      </p>

      {onRetry && (
        <button
          type="button"
          onClick={onRetry}
          className="mt-6 flex items-center gap-2 rounded-xl bg-primary px-5 py-2.5 text-sm font-semibold text-white transition hover:bg-primary-dark"
        >
          <RefreshCw size={17} />
          Try again
        </button>
      )}
    </div>
  );
}