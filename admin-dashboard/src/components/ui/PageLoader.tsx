import { LoaderCircle } from "lucide-react";

interface PageLoaderProps {
  message?: string;
}

export default function PageLoader({
  message = "Loading data...",
}: PageLoaderProps) {
  return (
    <div
      role="status"
      className="flex min-h-64 flex-col items-center justify-center rounded-2xl border border-divider bg-white p-8"
    >
      <LoaderCircle
        size={32}
        className="animate-spin text-primary"
      />

      <p className="mt-4 text-sm text-muted">
        {message}
      </p>
    </div>
  );
}