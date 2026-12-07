import { formatEnum } from "../../utils/formatters";

interface StatusBadgeProps {
  status: string;
}

const statusStyles: Record<string, string> = {
  OPEN: "bg-blue-50 text-blue-700",
  IN_PROGRESS: "bg-amber-50 text-amber-700",
  COMPLETED: "bg-green-50 text-green-700",
  CANCELLED: "bg-slate-100 text-slate-600",

  PENDING: "bg-amber-50 text-amber-700",
  UNDER_REVIEW: "bg-blue-50 text-blue-700",
  RESOLVED: "bg-green-50 text-green-700",
  DISMISSED: "bg-slate-100 text-slate-600",

  ACCEPTED: "bg-green-50 text-green-700",
  REJECTED: "bg-red-50 text-red-700",

  VERIFIED: "bg-green-50 text-green-700",
  UNVERIFIED: "bg-amber-50 text-amber-700",

  ACTIVE: "bg-green-50 text-green-700",
  SUSPENDED: "bg-red-50 text-red-700",
  HIDDEN: "bg-red-50 text-red-700",
  VISIBLE: "bg-green-50 text-green-700",

  ADMIN: "bg-violet-50 text-violet-700",
  USER: "bg-slate-100 text-slate-700",
};

export default function StatusBadge({
  status,
}: StatusBadgeProps) {
  const style =
    statusStyles[status] ??
    "bg-slate-100 text-slate-700";

  return (
    <span
      className={`inline-flex whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-medium ${style}`}
    >
      {formatEnum(status)}
    </span>
  );
}