import { useState } from "react";

import type { FormEvent } from "react";

import {
  AlertTriangle,
  ShieldCheck,
  LoaderCircle,
  AlertCircle,
} from "lucide-react";

import Modal from "./Modal";

interface ModerationDialogProps {
  title: string;
  description: string;
  targetName: string;
  actionLabel: string;
  destructive?: boolean;
  onConfirm: (reason: string) => Promise<void>;
  onClose: () => void;
}

export default function ModerationDialog({
  title,
  description,
  targetName,
  actionLabel,
  destructive = false,
  onConfirm,
  onClose,
}: ModerationDialogProps) {
  const [reason, setReason] = useState("");
  const [busy, setBusy] = useState(false);

  const [error, setError] =
    useState<string | null>(null);

  const valid =
    reason.trim().length >= 3 &&
    reason.trim().length <= 1000;

  async function handleSubmit(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    if (!valid || busy) return;

    setBusy(true);
    setError(null);

    try {
      await onConfirm(reason.trim());
    } catch (error) {
      setError(
        error instanceof Error
          ? error.message
          : "Unable to complete the moderation action.",
      );

      setBusy(false);
    }
  }

  return (
    <Modal
      title={title}
      onClose={onClose}
      busy={busy}
    >
      <form onSubmit={handleSubmit}>
        <div
          className={`flex items-start gap-3 rounded-xl p-4 ${
            destructive
              ? "bg-red-50 text-red-800"
              : "bg-green-50 text-green-800"
          }`}
        >
          {destructive ? (
            <AlertTriangle
              size={21}
              className="shrink-0"
            />
          ) : (
            <ShieldCheck
              size={21}
              className="shrink-0"
            />
          )}

          <div>
            <p className="font-semibold">
              {targetName}
            </p>

            <p className="mt-1 text-sm leading-relaxed">
              {description}
            </p>
          </div>
        </div>

        <div className="mt-5">
          <label
            htmlFor="moderation-reason"
            className="text-sm font-medium text-heading"
          >
            Reason for this action
          </label>

          <textarea
            id="moderation-reason"
            value={reason}
            disabled={busy}
            required
            minLength={3}
            maxLength={1000}
            rows={5}
            onChange={(event) =>
              setReason(event.target.value)
            }
            placeholder="Explain why this moderation action is necessary..."
            className="mt-2 w-full resize-y rounded-xl border border-divider p-3 text-sm outline-none focus:border-primary focus:ring-2 focus:ring-primary/10"
          />

          <div className="mt-1 flex justify-between gap-3 text-xs text-muted">
            <span>
              Required. Recorded in the moderation log.
            </span>

            <span>{reason.length}/1000</span>
          </div>
        </div>

        {error && (
          <div
            role="alert"
            className="mt-4 flex items-start gap-2 rounded-lg bg-red-50 p-3 text-sm text-red-700"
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
            className={`flex items-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold text-white transition disabled:cursor-not-allowed disabled:opacity-50 ${
              destructive
                ? "bg-red-600 hover:bg-red-700"
                : "bg-green-600 hover:bg-green-700"
            }`}
          >
            {busy && (
              <LoaderCircle
                size={17}
                className="animate-spin"
              />
            )}

            {busy
              ? "Processing..."
              : actionLabel}
          </button>
        </div>
      </form>
    </Modal>
  );
}