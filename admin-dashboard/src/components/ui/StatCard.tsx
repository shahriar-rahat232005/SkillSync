import type { LucideIcon } from "lucide-react";

import {
  motion,
  useReducedMotion,
} from "framer-motion";

import { formatNumber } from "../../utils/formatters";

interface StatCardProps {
  title: string;
  value: number | string;
  icon: LucideIcon;
  description?: string;
  color?: "blue" | "green" | "amber" | "purple" | "red";
  delay?: number;
}

const colorStyles = {
  blue: "bg-blue-50 text-blue-600",
  green: "bg-green-50 text-green-600",
  amber: "bg-amber-50 text-amber-600",
  purple: "bg-violet-50 text-violet-600",
  red: "bg-red-50 text-red-600",
};

export default function StatCard({
  title,
  value,
  icon: Icon,
  description,
  color = "blue",
  delay = 0,
}: StatCardProps) {
  const reducedMotion = useReducedMotion();

  return (
    <motion.article
      initial={
        reducedMotion
          ? false
          : { opacity: 0, y: 10 }
      }
      animate={{ opacity: 1, y: 0 }}
      transition={{
        duration: reducedMotion ? 0 : 0.25,
        delay: reducedMotion ? 0 : delay,
      }}
      className="min-w-0 rounded-2xl border border-divider bg-white p-5 shadow-sm"
    >
      <div className="flex items-start justify-between gap-3">
        <p className="text-sm font-medium text-muted">
          {title}
        </p>

        <div
          className={`shrink-0 rounded-xl p-3 ${colorStyles[color]}`}
        >
          <Icon size={22} />
        </div>
      </div>

      <p className="mt-3 break-words text-3xl font-bold tracking-tight text-heading">
        {typeof value === "number"
          ? formatNumber(value)
          : value}
      </p>

      {description && (
        <p className="mt-2 text-xs leading-relaxed text-muted">
          {description}
        </p>
      )}
    </motion.article>
  );
}