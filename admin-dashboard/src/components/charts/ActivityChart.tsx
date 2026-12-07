import {
  Area,
  AreaChart,
  CartesianGrid,
  Legend,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";

import type { DailyActivity } from "../../types/analytics";

import {
  formatChartDate,
  formatDate,
} from "../../utils/formatters";

interface ActivityChartProps {
  data: DailyActivity[];
  mode?: "growth" | "engagement";
}

export default function ActivityChart({
  data,
  mode = "growth",
}: ActivityChartProps) {
  const series =
    mode === "growth"
      ? [
          {
            key: "users",
            name: "New users",
            color: "#3157D5",
          },
          {
            key: "projects",
            name: "New projects",
            color: "#16A34A",
          },
        ]
      : [
          {
            key: "likes",
            name: "Likes",
            color: "#3157D5",
          },
          {
            key: "comments",
            name: "Comments",
            color: "#D97706",
          },
          {
            key: "messages",
            name: "Messages",
            color: "#7C3AED",
          },
        ];

  return (
    <div className="h-72 w-full min-w-0 sm:h-80">
      <ResponsiveContainer width="100%" height="100%">
        <AreaChart
          data={data}
          margin={{
            top: 10,
            right: 12,
            left: -20,
            bottom: 5,
          }}
        >
          <CartesianGrid
            strokeDasharray="4 4"
            stroke="#E9ECF2"
            vertical={false}
          />

          <XAxis
            dataKey="date"
            tickFormatter={formatChartDate}
            tick={{ fontSize: 11, fill: "#687386" }}
            tickLine={false}
            axisLine={false}
            minTickGap={22}
          />

          <YAxis
            allowDecimals={false}
            tick={{ fontSize: 11, fill: "#687386" }}
            tickLine={false}
            axisLine={false}
          />

          <Tooltip
            labelFormatter={(value) =>
              formatDate(`${String(value)}T12:00:00`)
            }
            contentStyle={{
              borderRadius: 12,
              border: "1px solid #E9ECF2",
              fontSize: 12,
            }}
          />

          <Legend
            wrapperStyle={{
              fontSize: 12,
              paddingTop: 15,
            }}
          />

          {series.map((item) => (
            <Area
              key={item.key}
              type="linear"
              dataKey={item.key}
              name={item.name}
              stroke={item.color}
              strokeWidth={2.5}
              fill={item.color}
              fillOpacity={0.08}
              activeDot={{ r: 5 }}
              isAnimationActive={false}
            />
          ))}
        </AreaChart>
      </ResponsiveContainer>
    </div>
  );
}