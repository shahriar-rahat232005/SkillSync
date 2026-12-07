import { LoaderCircle, ShieldCheck } from "lucide-react";

interface LoadingScreenProps {
  message?: string;
}

export default function LoadingScreen({
  message = "Verifying your administrator session...",
}: LoadingScreenProps) {
  return (
    <main className="flex min-h-screen items-center justify-center bg-surface p-6">
      <div className="flex flex-col items-center text-center">
        <div className="mb-6 rounded-2xl bg-primary p-4 text-white shadow-lg">
          <ShieldCheck size={36} />
        </div>

        <h1 className="text-2xl font-bold text-heading">
          SkillSync
        </h1>

        <p className="mt-1 text-sm text-muted">
          Administration Portal
        </p>

        <LoaderCircle
          className="mt-8 animate-spin text-primary"
          size={30}
        />

        <p
          role="status"
          className="mt-4 text-sm text-muted"
        >
          {message}
        </p>
      </div>
    </main>
  );
}