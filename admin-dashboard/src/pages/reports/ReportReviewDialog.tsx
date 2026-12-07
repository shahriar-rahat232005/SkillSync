import { useState } from "react";

import type { FormEvent } from "react";

import {
  AlertCircle,
  AlertTriangle,
  LoaderCircle,
  ShieldCheck,
} from "lucide-react";

import Modal from "../../components/ui/Modal";

import {
  REPORT_STATUSES,
  type ReviewStatus,
} from "../../types/reports";

interface ReportReviewDialogProps {
  targetLabel: string;
  status: ReviewStatus;
  onConfirm: (note: string) => Promise<void>;
  onClose: () => void;
}

export default function ReportReviewDialog({
  targetLabel,
  status,
  onConfirm,
  onClose,
}: ReportReviewDialogProps) {
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);

  const [error, setError] =
    useState<string | null>(null);

  const isFinal =
    status === "RESOLVED" ||
    status === "DISMISSED";

  const trimmedNote = note.trim();

  const valid =
    trimmedNote.length <= 2000 &&
    (
      trimmedNote.length >= 3 ||
      (!isFinal && trimmedNote.length === 0)
    );

  const title =
    status === "UNDER_REVIEW"
      ? "Start report investigation"
      : status === "RESOLVED"
        ? "Resolve report"
        : "Dismiss report";

  const description =
    status === "UNDER_REVIEW"
      ? "Mark this report as being investigated by an administrator."
      : status === "RESOLVED"
        ? "Finalize this report as resolved. Any necessary account or project moderation must be performed separately."
        : "Finalize this report as dismissed. This action does not change the reported account or project.";

  async function handleSubmit(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    if (!valid || busy) return;

    setBusy(true);
    setError(null);

    try {
      await onConfirm(trimmedNote);
    } catch (error) {
      setError(
        error instanceof Error
          ? error.message
          : "Unable to update the report.",
      );

      setBusy(false);
    }
  }

  return (
    <Modal
      title={title}
      busy={busy}
      onClose={onClose}
    >
      <form onSubmit={handleSubmit}>
        <div className="flex items-start gap-3 rounded-xl bg-blue-50 p-4 text-blue-800">
          <ShieldCheck
            size={22}
            className="shrink-0"
          />

          <div>
            <p className="break-words font-semibold">
              {targetLabel}
            </p>

            <p className="mt-1 text-sm leading-relaxed">
              {description}
            </p>

            <p className="mt-2 text-xs font-medium">
              New status: {REPORT_STATUSES[status]}
            </p>
          </div>
        </div>

        {isFinal && (
          <div className="mt-4 flex items-start gap-2 rounded-xl bg-amber-50 p-3 text-sm text-amber-800">
            <AlertTriangle
              size={19}
              className="shrink-0"
            />

            <p>
              This is a final report status.
              The report cannot be reopened through
              the current moderation workflow.
            </p>
          </div>
        )}

        <div className="mt-5">
          <label
            htmlFor="review-note"
            className="text-sm font-medium text-heading"
          >
            Internal administrator note
            {isFinal ? " *" : " (optional)"}
          </label>

          <textarea
            id="review-note"
            value={note}
            disabled={busy}
            required={isFinal}
            maxLength={2000}
            rows={5}
            onChange={(event) =>
              setNote(event.target.value)
            }
            placeholder="Document the investigation, evidence or reason for this decision..."
            className="mt-2 w-full resize-y rounded-xl border border-divider p-3 text-sm outline-none focus:border-primary focus:ring-2 focus:ring-primary/10"
          />

          <div className="mt-1 flex justify-between gap-3 text-xs text-muted">
            <span>
              Visible to administrators only.
            </span>

            <span>{note.length}/2000</span>
          </div>

          {isFinal && (
            <p className="mt-2 text-xs text-muted">
              A note of at least 3 characters is required.
            </p>
          )}
        </div>

        {error && (
          <div
            role="alert"
            className="mt-4 flex items-start gap-2 rounded-xl bg-red-50 p-3 text-sm text-red-700"
          >
            <AlertCircle
              size={18}
              className="shrink-0"
            />

            {error}
          </div>
        )}

        <div className="mt-6 flex justify-end gap-3">
          <button
            type="button"
            disabled={busy}
            onClick={onClose}
            className="rounded-xl border border-divider px-4 py-2.5 text-sm font-medium text-heading hover:bg-surface disabled:opacity-50"
          >
            Cancel
          </button>

          <button
            type="submit"
            disabled={!valid || busy}
            className="flex items-center gap-2 rounded-xl bg-primary px-4 py-2.5 text-sm font-semibold text-white hover:bg-primary-dark disabled:cursor-not-allowed disabled:opacity-50"
          >
            {busy && (
              <LoaderCircle
                size={17}
                className="animate-spin"
              />
            )}

            {busy ? "Processing..." : title}
          </button>
        </div>
      </form>
    </Modal>
  );
}