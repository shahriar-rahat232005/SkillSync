
import { randomUUID } from "node:crypto";

import type {
  UploadApiOptions,
  UploadApiResponse,
} from "cloudinary";

import cloudinary from "../config/cloudinary";

import type {
  MediaResourceType,
  ValidatedMedia,
} from "../validators/media.validator";

export type MediaPurpose =
  | "profile"
  | "project-cover"
  | "project-attachment";

export interface UploadedMedia {
  url: string;
  publicId: string;
  resourceType: MediaResourceType;
  mimeType: string;
  fileName: string;
  sizeBytes: number;
}

export class CloudinaryServiceError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "CloudinaryServiceError";
  }
}

// Separate media into logical Cloudinary namespaces.
const MEDIA_FOLDERS: Record<MediaPurpose, string> = {
  profile: "skillsync/profiles",
  "project-cover": "skillsync/projects/covers",
  "project-attachment":
    "skillsync/projects/attachments",
};

// Upload a buffer directly without creating
// a temporary local file.
function uploadBuffer(
  buffer: Buffer,
  options: UploadApiOptions,
): Promise<UploadApiResponse> {
  return new Promise((resolve, reject) => {
    const stream = cloudinary.uploader.upload_stream(
      options,
      (error, result) => {
        if (error) {
          reject(error);
          return;
        }

        if (!result) {
          reject(
            new CloudinaryServiceError(
              "Cloudinary returned no upload result",
            ),
          );

          return;
        }

        resolve(result);
      },
    );

    stream.once("error", reject);
    stream.end(buffer);
  });
}

// Upload a previously validated media file.
export async function uploadMedia(
  buffer: Buffer,
  media: ValidatedMedia,
  purpose: MediaPurpose,
): Promise<UploadedMedia> {
  if (!buffer.length) {
    throw new CloudinaryServiceError(
      "Cannot upload an empty file",
    );
  }

  if (
    purpose !== "project-attachment" &&
    media.resourceType !== "image"
  ) {
    throw new CloudinaryServiceError(
      "This upload requires an image",
    );
  }

  // Generate a unique identifier for every upload.
  // Raw files retain their extension.
  const uniqueId = randomUUID();

  const assetName =
    media.resourceType === "raw"
      ? `${uniqueId}.${media.extension}`
      : uniqueId;

  const publicId =
    `${MEDIA_FOLDERS[purpose]}/${assetName}`;

  const options: UploadApiOptions = {
    public_id: publicId,
    resource_type: media.resourceType,
    type: "upload",
    overwrite: false,
    use_filename: false,
    unique_filename: false,
    timeout: 60000,
  };

  try {
    const result = await uploadBuffer(
      buffer,
      options,
    );

    if (
      !result.secure_url ||
      !result.public_id ||
      result.resource_type !== media.resourceType
    ) {
      // Attempt to remove an unexpected upload result.
      if (result.public_id) {
        try {
          await cloudinary.uploader.destroy(
            result.public_id,
            {
              resource_type: result.resource_type,
              type: "upload",
              invalidate: true,
            },
          );
        } catch (cleanupError) {
          console.error(
            "Unexpected asset cleanup failed:",
            cleanupError,
          );
        }
      }

      throw new CloudinaryServiceError(
        "Cloudinary returned invalid media information",
      );
    }

    return {
      url: result.secure_url,
      publicId: result.public_id,
      resourceType: media.resourceType,
      mimeType: media.mimeType,
      fileName: media.fileName,
      sizeBytes: result.bytes,
    };
  } catch (error) {
    console.error("Cloudinary upload failed:", error);

    throw new CloudinaryServiceError(
      "Unable to upload the file to cloud storage",
    );
  }
}

// Delete an existing Cloudinary asset.
export async function deleteMedia(
  publicId: string,
  resourceType: MediaResourceType = "image",
): Promise<void> {
  if (!publicId.trim()) {
    throw new CloudinaryServiceError(
      "A media public ID is required",
    );
  }

  try {
    const result = await cloudinary.uploader.destroy(
      publicId,
      {
        resource_type: resourceType,
        type: "upload",
        invalidate: true,
      },
    );

    // Treat an already-deleted asset as successful.
    if (
      result.result !== "ok" &&
      result.result !== "not found"
    ) {
      throw new CloudinaryServiceError(
        "Cloudinary could not delete the asset",
      );
    }
  } catch (error) {
    console.error(
      "Cloudinary deletion failed:",
      error,
    );

    throw new CloudinaryServiceError(
      "Unable to delete the file from cloud storage",
    );
  }
}

// Best-effort cleanup for replaced images or uploads
// that could not be saved to the database.
export async function deleteMediaSafely(
  publicId: string | null | undefined,
  resourceType: MediaResourceType = "image",
): Promise<boolean> {
  if (!publicId) {
    return true;
  }

  try {
    await deleteMedia(publicId, resourceType);
    return true;
  } catch {
    console.error(
      `Cloudinary cleanup required for asset: ${publicId}`,
    );

    return false;
  }
}
