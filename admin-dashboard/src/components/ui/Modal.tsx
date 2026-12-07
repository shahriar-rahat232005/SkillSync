import {
  useEffect,
  useId,
  useRef,
} from "react";

import type { ReactNode } from "react";

import { X } from "lucide-react";

interface ModalProps {
  title: string;
  description?: string;
  children: ReactNode;
  onClose: () => void;
  busy?: boolean;
  wide?: boolean;
}

export default function Modal({
  title,
  description,
  children,
  onClose,
  busy = false,
  wide = false,
}: ModalProps) {
  const dialogRef =
    useRef<HTMLDialogElement>(null);

  const titleId = useId();
  const descriptionId = useId();

  useEffect(() => {
    const dialog = dialogRef.current;

    if (!dialog) return;

    const previousOverflow =
      document.body.style.overflow;

    document.body.style.overflow = "hidden";

    if (!dialog.open) {
      dialog.showModal();
    }

    return () => {
      if (dialog.open) {
        dialog.close();
      }

      document.body.style.overflow =
        previousOverflow;
    };
  }, []);

  return (
    <dialog
      ref={dialogRef}
      aria-labelledby={titleId}
      aria-describedby={
        description
          ? descriptionId
          : undefined
      }
      onCancel={(event) => {
        event.preventDefault();

        if (!busy) {
          onClose();
        }
      }}
      className={`fixed inset-0 m-auto max-h-[90dvh] w-[calc(100%-2rem)] overflow-y-auto rounded-2xl border border-divider bg-white p-0 text-heading shadow-2xl backdrop:bg-slate-950/50 ${
        wide ? "max-w-3xl" : "max-w-lg"
      }`}
    >
      <div className="sticky top-0 z-10 flex items-start justify-between gap-4 border-b border-divider bg-white p-5">
        <div>
          <h2
            id={titleId}
            className="text-lg font-semibold"
          >
            {title}
          </h2>

          {description && (
            <p
              id={descriptionId}
              className="mt-1.5 text-sm leading-relaxed text-muted"
            >
              {description}
            </p>
          )}
        </div>

        <button
          type="button"
          aria-label="Close dialog"
          disabled={busy}
          onClick={onClose}
          className="shrink-0 rounded-lg p-2 text-muted transition hover:bg-surface hover:text-heading disabled:opacity-40"
        >
          <X size={20} />
        </button>
      </div>

      <div className="p-5 sm:p-6">
        {children}
      </div>
    </dialog>
  );
}