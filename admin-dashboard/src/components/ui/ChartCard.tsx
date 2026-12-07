import type { ReactNode } from "react";

interface ChartCardProps {
  title: string;
  description?: string;
  children: ReactNode;
  actions?: ReactNode;
}

export default function ChartCard({
  title,
  description,
  children,
  actions,
}: ChartCardProps) {
  return (
    <section className="min-w-0 rounded-2xl border border-divider bg-white p-5 shadow-sm sm:p-6">
      <div className="mb-6 flex flex-wrap items-start justify-between gap-3">
        <div>
          <h2 className="text-base font-semibold text-heading">
            {title}
          </h2>

          {description && (
            <p className="mt-1.5 text-xs leading-relaxed text-muted">
              {description}
            </p>
          )}
        </div>

        {actions}
      </div>

      {children}
    </section>
  );
}