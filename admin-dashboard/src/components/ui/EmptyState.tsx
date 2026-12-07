import type { ReactNode } from "react";
import type { LucideIcon } from "lucide-react";

import { Inbox } from "lucide-react";

interface EmptyStateProps {
  icon?: LucideIcon;
  title: string;
  description?: string;
  actions?: ReactNode;
}

export default function EmptyState({
  icon: Icon = Inbox,
  title,
  description,
  actions,
}: EmptyStateProps) {
  return (
    <div className="flex flex-col items-center justify-center px-6 py-16 text-center">
      <div className="mb-5 rounded-2xl bg-primary/10 p-4 text-primary">
        <Icon size={32} strokeWidth={1.7} />
      </div>

      <h2 className="text-lg font-semibold text-heading">
        {title}
      </h2>

      {description && (
        <p className="mt-2 max-w-md text-sm leading-relaxed text-muted">
          {description}
        </p>
      )}

      {actions && (
        <div className="mt-6 flex flex-wrap justify-center gap-3">
          {actions}
        </div>
      )}
    </div>
  );
}