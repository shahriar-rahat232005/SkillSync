
import { z } from "zod";

// Maximum permitted upload sizes.
export const MAX_IMAGE_SIZE = 5 * 1024 * 1024;
export const MAX_ATTACHMENT_SIZE = 10 * 1024 * 1024;

// Supported image formats.
export const ALLOWED_IMAGE_MIME_TYPES = [
  "image/jpeg",
  "image/png",
  "image/webp",
] as const;

// Supported attachment formats.
export const ALLOWED_ATTACHMENT_MIME_TYPES = [
  ...ALLOWED_IMAGE_MIME_TYPES,
  "application/pdf",
] as const;

export type MediaKind = "image" | "attachment";

export type MediaMimeType =
  (typeof ALLOWED_ATTACHMENT_MIME_TYPES)[number];

export type MediaResourceType = "image" | "raw";

export interface ValidatedMedia {
  mimeType: MediaMimeType;
  resourceType: MediaResourceType;
  extension: string;
  fileName: string;
  sizeBytes: number;
}

export const mediaIdSchema = z
  .string()
  .trim()
  .min(1)
  .max(191);

export class MediaValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "MediaValidationError";
  }
}

// Check whether the buffer starts with the supplied bytes.
function startsWithBytes(
  buffer: Buffer,
  bytes: number[],
): boolean {
  if (buffer.length < bytes.length) {
    return false;
  }

  return bytes.every(
    (byte, index) => buffer[index] === byte,
  );
}

// Detect the actual file format using its signature.
export function detectMediaMimeType(
  buffer: Buffer,
): MediaMimeType | null {
  // JPEG signature.
  if (startsWithBytes(buffer, [0xff, 0xd8, 0xff])) {
    return "image/jpeg";
  }

  // PNG signature.
  if (
    startsWithBytes(buffer, [
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
    ])
  ) {
    return "image/png";
  }

  // WebP signature.
  if (
    buffer.length >= 12 &&
    buffer.toString("ascii", 0, 4) === "RIFF" &&
    buffer.toString("ascii", 8, 12) === "WEBP"
  ) {
    return "image/webp";
  }

  // PDF signature.
  if (
    buffer.length >= 5 &&
    buffer.toString("ascii", 0, 5) === "%PDF-"
  ) {
    return "application/pdf";
  }

  return null;
}

// Return the correct extension for a detected format.
function getExtension(
  mimeType: MediaMimeType,
): string {
  switch (mimeType) {
    case "image/jpeg":
      return "jpg";

    case "image/png":
      return "png";

    case "image/webp":
      return "webp";

    case "application/pdf":
      return "pdf";
  }
}

// Sanitize the original filename and enforce
// the extension detected from the file contents.
function sanitizeFileName(
  originalName: string,
  extension: string,
): string {
  const baseName =
    originalName.split(/[\\/]/).pop() || "file";

  const cleaned = baseName
    .replace(/[\u0000-\u001f\u007f]/g, "")
    .replace(/[<>:"/\\|?*]/g, "_")
    .trim();

  const withoutExtension = cleaned
    .replace(/\.[^.]*$/, "")
    .replace(/^[.\s]+|[.\s]+$/g, "");

  const safeName = Array.from(
    withoutExtension || "file",
  )
    .slice(0, 180)
    .join("");

  return `${safeName}.${extension}`;
}

// Validate the declared MIME type before buffering.
export function isAllowedMimeType(
  mimeType: string,
  kind: MediaKind,
): boolean {
  const allowed: readonly string[] =
    kind === "image"
      ? ALLOWED_IMAGE_MIME_TYPES
      : ALLOWED_ATTACHMENT_MIME_TYPES;

  return allowed.includes(mimeType.toLowerCase());
}

// Perform final validation using the actual file buffer.
export function validateMedia(
  file: Express.Multer.File,
  kind: MediaKind,
): ValidatedMedia {
  if (!file.buffer || file.buffer.length === 0) {
    throw new MediaValidationError(
      "The uploaded file is empty",
    );
  }

  const sizeBytes = file.buffer.length;

  const maxSize =
    kind === "image"
      ? MAX_IMAGE_SIZE
      : MAX_ATTACHMENT_SIZE;

  if (sizeBytes > maxSize) {
    throw new MediaValidationError(
      kind === "image"
        ? "Image size must not exceed 5 MB"
        : "Attachment size must not exceed 10 MB",
    );
  }

  const detectedMimeType = detectMediaMimeType(
    file.buffer,
  );

  if (!detectedMimeType) {
    throw new MediaValidationError(
      "Unsupported or invalid file format",
    );
  }

  if (
    !isAllowedMimeType(detectedMimeType, kind)
  ) {
    throw new MediaValidationError(
      kind === "image"
        ? "Only JPEG, PNG and WebP images are allowed"
        : "Only PDF, JPEG, PNG and WebP files are allowed",
    );
  }

  if (
    detectedMimeType !== file.mimetype.toLowerCase()
  ) {
    throw new MediaValidationError(
      "The file content does not match its declared type",
    );
  }

  const extension = getExtension(
    detectedMimeType,
  );

  return {
    mimeType: detectedMimeType,

    resourceType:
      detectedMimeType === "application/pdf"
        ? "raw"
        : "image",

    extension,

    fileName: sanitizeFileName(
      file.originalname,
      extension,
    ),

    sizeBytes,
  };
}
