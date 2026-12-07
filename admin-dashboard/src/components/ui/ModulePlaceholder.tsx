import type { LucideIcon } from "lucide-react";

import PageHeader from "./PageHeader";
import EmptyState from "./EmptyState";

interface ModulePlaceholderProps {
  title: string;
  description: string;
  icon: LucideIcon;
  features: string[];
}

export default function ModulePlaceholder({
  title,
  description,
  icon,
  features,
}: ModulePlaceholderProps) {
  return (
    <>
      <PageHeader
        title={title}
        description={description}
      />

      <section className="rounded-2xl border border-divider bg-white shadow-sm">
        <EmptyState
          icon={icon}
          title={`${title} workspace`}
          description="The secure workspace is ready. Data integration for this module is not yet available."
        />
      </section>

      <section className="mt-6 rounded-2xl border border-divider bg-white p-6">
        <h2 className="font-semibold text-heading">
          Planned capabilities
        </h2>

        <div className="mt-4 grid gap-3 sm:grid-cols-2">
          {features.map((feature) => (
            <div
              key={feature}
              className="flex items-center gap-3 rounded-xl bg-surface p-4 text-sm text-muted"
            >
              <span className="h-2 w-2 shrink-0 rounded-full bg-primary" />
              {feature}
            </div>
          ))}
        </div>
      </section>
    </>
  );
}