import {
  Cell,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
} from "recharts";

import { PieChart as PieChartIcon } from "lucide-react";

import EmptyState from "../ui/EmptyState";

import {
  formatNumber,
  formatPercentage,
} from "../../utils/formatters";

export interface DistributionItem {
  name: string;
  count: number;
  color?: string;
}

interface DistributionChartProps {
  data: DistributionItem[];
  centerLabel?: string;
}

const palette = [
  "#3157D5",
  "#16A34A",
  "#D97706",
  "#7C3AED",
  "#0891B2",
  "#DB2777",
  "#64748B",
  "#EA580C",
  "#0D9488",
];

export default function DistributionChart({
  data,
  centerLabel = "Total",
}: DistributionChartProps) {
  const total = data.reduce(
    (sum, item) => sum + item.count,
    0,
  );

  if (total === 0) {
    return (
      <EmptyState
        icon={PieChartIcon}
        title="No data available"
        description="This distribution will appear when records are available."
      />
    );
  }

  const chartData = data
    .filter((item) => item.count > 0)
    .map((item, index) => ({
      ...item,
      color:
        item.color ??
        palette[index % palette.length],
    }));

  return (
    <div>
      <div className="relative h-56 w-full">
        <ResponsiveContainer width="100%" height="100%">
          <PieChart>
            <Pie
              data={chartData}
              dataKey="count"
              nameKey="name"
              cx="50%"
              cy="50%"
              innerRadius={65}
              outerRadius={95}
              paddingAngle={2}
              stroke="none"
              isAnimationActive={false}
            >
              {chartData.map((item) => (
                <Cell
                  key={item.name}
                  fill={item.color}
                />
              ))}
            </Pie>

            <Tooltip
              contentStyle={{
                borderRadius: 12,
                border: "1px solid #E9ECF2",
                fontSize: 12,
              }}
            />
          </PieChart>
        </ResponsiveContainer>

        <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center">
          <p className="text-2xl font-bold text-heading">
            {formatNumber(total)}
          </p>

          <p className="text-xs text-muted">
            {centerLabel}
          </p>
        </div>
      </div>

      <div className="mt-4 space-y-3">
        {chartData.map((item) => (
          <div
            key={item.name}
            className="flex items-center justify-between gap-3 text-xs"
          >
            <div className="flex min-w-0 items-center gap-2">
              <span
                className="h-2.5 w-2.5 shrink-0 rounded-full"
                style={{
                  backgroundColor: item.color,
                }}
              />

              <span className="text-muted">
                {item.name}
              </span>
            </div>

            <div className="flex shrink-0 items-center gap-3">
              <span className="font-semibold text-heading">
                {formatNumber(item.count)}
              </span>

              <span className="w-12 text-right text-muted">
                {formatPercentage(item.count, total)}
              </span>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}