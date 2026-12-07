const numberFormatter = new Intl.NumberFormat("en-US");

const dateFormatter = new Intl.DateTimeFormat("en-GB", {
  day: "numeric",
  month: "short",
  year: "numeric",
});

const dateTimeFormatter = new Intl.DateTimeFormat("en-GB", {
  day: "numeric",
  month: "short",
  year: "numeric",
  hour: "2-digit",
  minute: "2-digit",
});

const chartDateFormatter = new Intl.DateTimeFormat("en-GB", {
  day: "numeric",
  month: "short",
  timeZone: "UTC",
});

export function formatNumber(value: number): string {
  return numberFormatter.format(value);
}

export function formatDate(
  value?: string | null,
): string {
  if (!value) return "Not specified";

  const date = new Date(value);

  if (Number.isNaN(date.getTime())) {
    return "Unavailable";
  }

  return dateFormatter.format(date);
}

export function formatDateTime(
  value?: string | null,
): string {
  if (!value) return "Unavailable";

  const date = new Date(value);

  if (Number.isNaN(date.getTime())) {
    return "Unavailable";
  }

  return dateTimeFormatter.format(date);
}

export function formatChartDate(value: string): string {
  const date = new Date(value);

  return Number.isNaN(date.getTime())
    ? value
    : chartDateFormatter.format(date);
}

export function formatEnum(value: string): string {
  return value
    .toLowerCase()
    .split("_")
    .map((word) =>
      word.charAt(0).toUpperCase() + word.slice(1),
    )
    .join(" ");
}

export function formatPercentage(
  numerator: number,
  denominator: number,
): string {
  if (denominator <= 0) return "0%";

  return `${((numerator / denominator) * 100).toFixed(1)}%`;
}