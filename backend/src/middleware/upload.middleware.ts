
import type {
  Request,
  Response,
  NextFunction,
  RequestHandler,
} from "express";

import multer from "multer";

import {
  MAX_IMAGE_SIZE,
  MAX_ATTACHMENT_SIZE,
  MediaValidationError,
  isAllowedMimeType,
  validateMedia,
  type MediaKind,
  type ValidatedMedia,
} from "../validators/media.validator";

// Extend the Express request with validated
// media metadata.
declare global {
  namespace Express {
    interface Request {
      validatedMedia?: ValidatedMedia;
    }
  }
}

// Keep uploaded files in memory temporarily.
// Files will be transferred directly to Cloudinary.
const storage = multer.memoryStorage();

function createUploadMiddleware(
  kind: MediaKind,
): RequestHandler {
  const maxSize =
    kind === "image"
      ? MAX_IMAGE_SIZE
      : MAX_ATTACHMENT_SIZE;

  const upload = multer({
    storage,

    limits: {
      fileSize: maxSize,
      files: 1,
      fields: 0,
      parts: 2,
      fieldNameSize: 100,
    },

    fileFilter: (_req, file, callback) => {
      if (
        !isAllowedMimeType(file.mimetype, kind)
      ) {
        callback(
          new MediaValidationError(
            kind === "image"
              ? "Only JPEG, PNG and WebP images are allowed"
              : "Only PDF, JPEG, PNG and WebP files are allowed",
          ),
        );

        return;
      }

      callback(null, true);
    },
  }).single("file");

  return (
    req: Request,
    res: Response,
    next: NextFunction,
  ): void => {
    if (!req.is("multipart/form-data")) {
      res.status(415).json({
        success: false,
        message:
          "Content-Type must be multipart/form-data",
      });

      return;
    }

    upload(req, res, (error: unknown) => {
      // Handle Multer upload errors.
      if (error instanceof multer.MulterError) {
        if (error.code === "LIMIT_FILE_SIZE") {
          res.status(413).json({
            success: false,
            message:
              kind === "image"
                ? "Image size must not exceed 5 MB"
                : "Attachment size must not exceed 10 MB",
          });

          return;
        }

        if (
          error.code === "LIMIT_UNEXPECTED_FILE" ||
          error.code === "LIMIT_FILE_COUNT"
        ) {
          res.status(400).json({
            success: false,
            message:
              "Upload exactly one file using the field named 'file'",
          });

          return;
        }

        res.status(400).json({
          success: false,
          message: "Invalid file upload request",
        });

        return;
      }

      // Handle unsupported MIME types.
      if (error instanceof MediaValidationError) {
        res.status(400).json({
          success: false,
          message: error.message,
        });

        return;
      }

      if (error) {
        console.error("Upload middleware error:", error);

        res.status(400).json({
          success: false,
          message: "Unable to process the uploaded file",
        });

        return;
      }

      // Ensure that a file was supplied.
      if (!req.file) {
        res.status(400).json({
          success: false,
          message: "A file is required",
        });

        return;
      }

      // Validate the actual file contents.
      try {
        req.validatedMedia = validateMedia(
          req.file,
          kind,
        );
      } catch (validationError) {
        if (
          validationError instanceof MediaValidationError
        ) {
          res.status(400).json({
            success: false,
            message: validationError.message,
          });

          return;
        }

        console.error(
          "Media validation error:",
          validationError,
        );

        res.status(500).json({
          success: false,
          message: "Unable to validate uploaded file",
        });

        return;
      }

      next();
    });
  };
}

// Middleware for profile pictures and project covers.
export const uploadImage =
  createUploadMiddleware("image");

// Middleware for project attachments.
export const uploadAttachment =
  createUploadMiddleware("attachment");
