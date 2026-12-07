import { RefreshCw } from "lucide-react";

interface RefreshButtonProps {
  onClick: () => void;
  loading?: boolean;
}

export default function RefreshButton({
  onClick,
  loading = false,
}: RefreshButtonProps) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={loading}
      className="flex items-center gap-2 rounded-xl border border-divider bg-white px-4 py-2.5 text-sm font-medium text-heading transition hover:border-primary/30 hover:text-primary disabled:cursor-not-allowed disabled:opacity-60"
    >
      <RefreshCw
        size={17}
        className={loading ? "animate-spin" : ""}
      />

      {loading ? "Refreshing..." : "Refresh"}
    </button>
  );
}