import {
  Bar,
  BarChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";

import type { RatingCount } from "../../types/analytics";

interface RatingChartProps {
  data: RatingCount[];
}

export default function RatingChart({
  data,
}: RatingChartProps) {
  const chartData = data.map((item) => ({
    ...item,
    label: `${item.score} star${item.score === 1 ? "" : "s"}`,
  }));

  return (
    <div className="h-72 w-full">
      <ResponsiveContainer width="100%" height="100%">
        <BarChart
          data={chartData}
          margin={{
            top: 10,
            right: 10,
            left: -20,
            bottom: 0,
          }}
        >
          <CartesianGrid
            strokeDasharray="4 4"
            stroke="#E9ECF2"
            vertical={false}
          />

          <XAxis
            dataKey="label"
            tick={{ fontSize: 11, fill: "#687386" }}
            tickLine={false}
            axisLine={false}
          />

          <YAxis
            allowDecimals={false}
            tick={{ fontSize: 11, fill: "#687386" }}
            tickLine={false}
            axisLine={false}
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
            name="Ratings"
            fill="#D97706"
            radius={[6, 6, 0, 0]}
            maxBarSize={48}
            isAnimationActive={false}
          />
        </BarChart>
      </ResponsiveContainer>
    </div>
  );
}