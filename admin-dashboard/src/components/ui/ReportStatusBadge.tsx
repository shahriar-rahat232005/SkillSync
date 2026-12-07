import {
  Clock3,
  Search,
  CheckCircle2,
  XCircle,
} from "lucide-react";

import {
  REPORT_STATUSES,
  type ReportStatus,
} from "../../types/reports";

interface ReportStatusBadgeProps {
  status: ReportStatus;
}

const styles = {
  PENDING: {
    className: "bg-amber-50 text-amber-700",
    icon: Clock3,
  },
  UNDER_REVIEW: {
    className: "bg-blue-50 text-blue-700",
    icon: Search,
  },
  RESOLVED: {
    className: "bg-green-50 text-green-700",
    icon: CheckCircle2,
  },
  DISMISSED: {
    className: "bg-slate-100 text-slate-600",
    icon: XCircle,
  },
};

export default function ReportStatusBadge({
  status,
}: ReportStatusBadgeProps) {
  const style = styles[status];
  const Icon = style.icon;

  return (
    <span
      className={`inline-flex items-center gap-1.5 whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-medium ${style.className}`}
    >
      <Icon size={13} />

      {REPORT_STATUSES[status]}
    </span>
  );
}