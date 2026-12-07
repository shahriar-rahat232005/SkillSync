import {
  Bar,
  BarChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";

import { FolderKanban } from "lucide-react";

import type { CategoryCount } from "../../types/analytics";

import { formatEnum } from "../../utils/formatters";

import EmptyState from "../ui/EmptyState";

interface CategoryChartProps {
  data: CategoryCount[];
}

export default function CategoryChart({
  data,
}: CategoryChartProps) {
  const chartData = [...data]
    .filter((item) => item.count > 0)
    .sort((a, b) => b.count - a.count)
    .map((item) => ({
      name: formatEnum(item.category),
      count: item.count,
    }));

  if (chartData.length === 0) {
    return (
      <EmptyState
        icon={FolderKanban}
        title="No project categories"
        description="Category statistics will appear when projects are created."
      />
    );
  }

  const height = Math.max(
    250,
    chartData.length * 42 + 40,
  );

  return (
    <div
      className="w-full"
      style={{ height }}
    >
      <ResponsiveContainer width="100%" height="100%">
        <BarChart
          data={chartData}
          layout="vertical"
          margin={{
            top: 5,
            right: 15,
            left: 5,
            bottom: 5,
          }}
        >
          <CartesianGrid
            strokeDasharray="4 4"
            stroke="#E9ECF2"
            horizontal={false}
          />

          <XAxis
            type="number"
            allowDecimals={false}
            tick={{ fontSize: 11, fill: "#687386" }}
            axisLine={false}
            tickLine={false}
          />

          <YAxis
            type="category"
            dataKey="name"
            width={110}
            tick={{ fontSize: 11, fill: "#687386" }}
            axisLine={false}
            tickLine={false}
          />

          <Tooltip
            cursor={{ fill: "#F7F8FC" }}
            contentStyle={{
              borderRadius: 12,
              border: "1px solid #E9ECF2",
              fontSize: 12,
            }}
          />

          <Bar
            dataKey="count"
            name="Projects"
            fill="#3157D5"
            radius={[0, 6, 6, 0]}
            maxBarSize={25}
            isAnimationActive={false}
          />
        </BarChart>
      </ResponsiveContainer>
    </div>
  );
}