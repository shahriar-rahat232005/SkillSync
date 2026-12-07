import {
  ChevronLeft,
  ChevronRight,
} from "lucide-react";

import type {
  Pagination as PaginationData,
} from "../../types/users";

import { formatNumber } from "../../utils/formatters";

interface PaginationProps {
  pagination: PaginationData;
  onPageChange: (page: number) => void;
  onLimitChange: (limit: number) => void;
  disabled?: boolean;
}

export default function Pagination({
  pagination,
  onPageChange,
  onLimitChange,
  disabled = false,
}: PaginationProps) {
  const {
    page,
    limit,
    total,
    totalPages,
    hasNextPage,
    hasPreviousPage,
  } = pagination;

  const first =
    total === 0
      ? 0
      : Math.min((page - 1) * limit + 1, total);

  const last = Math.min(page * limit, total);

  const firstPage = Math.max(1, page - 2);

  const lastPage = Math.min(totalPages, page + 2);

  const pages = Array.from(
    {
      length: Math.max(
        0,
        lastPage - firstPage + 1,
      ),
    },
    (_, index) => firstPage + index,
  );

  const buttonStyle =
    "flex h-9 min-w-9 items-center justify-center rounded-lg border border-divider bg-white px-2 text-sm text-heading transition hover:border-primary hover:text-primary disabled:cursor-not-allowed disabled:opacity-40";

  return (
    <div className="flex flex-wrap items-center justify-between gap-4 border-t border-divider p-4">
      <div className="flex flex-wrap items-center gap-4">
        <p className="text-xs text-muted">
          Showing {formatNumber(first)}–
          {formatNumber(last)} of{" "}
          {formatNumber(total)} records
        </p>

        <div className="flex items-center gap-2">
          <label
            htmlFor="page-size"
            className="text-xs text-muted"
          >
            Rows:
          </label>

          <select
            id="page-size"
            value={limit}
            disabled={disabled}
            onChange={(event) =>
              onLimitChange(
                Number(event.target.value),
              )
            }
            className="rounded-lg border border-divider bg-white px-2 py-1.5 text-xs text-heading outline-none focus:border-primary"
          >
            {[10, 20, 50].map((size) => (
              <option
                key={size}
                value={size}
              >
                {size}
              </option>
            ))}
          </select>
        </div>
      </div>

      <nav
        aria-label="Pagination"
        className="flex items-center gap-1.5"
      >
        <button
          type="button"
          aria-label="Previous page"
          disabled={
            disabled || !hasPreviousPage
          }
          onClick={() =>
            onPageChange(page - 1)
          }
          className={buttonStyle}
        >
          <ChevronLeft size={17} />
        </button>

        {pages.map((item) => (
          <button
            key={item}
            type="button"
            aria-label={`Page ${item}`}
            aria-current={
              item === page
                ? "page"
                : undefined
            }
            disabled={disabled}
            onClick={() =>
              onPageChange(item)
            }
            className={
              item === page
                ? "flex h-9 min-w-9 items-center justify-center rounded-lg bg-primary px-2 text-sm font-semibold text-white"
                : buttonStyle
            }
          >
            {item}
          </button>
        ))}

        <button
          type="button"
          aria-label="Next page"
          disabled={
            disabled || !hasNextPage
          }
          onClick={() =>
            onPageChange(page + 1)
          }
          className={buttonStyle}
        >
          <ChevronRight size={17} />
        </button>
      </nav>
    </div>
  );
}