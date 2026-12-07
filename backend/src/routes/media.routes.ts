import { Router } from "express";

import type {
  Response,
  NextFunction,
} from "express";

import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requireVisibleProject,
} from "../middleware/project-moderation.middleware";

import {
  uploadImage,
  uploadAttachment,
} from "../middleware/upload.middleware";

import {
  mediaIdSchema,
  type MediaResourceType,
} from "../validators/media.validator";

import {
  uploadMedia,
  deleteMediaSafely,
  CloudinaryServiceError,
} from "../services/cloudinary.service";

const router = Router();

const MAX_PROJECT_ATTACHMENTS = 10;
const MAX_CONCURRENT_UPLOADS = 5;

const activeUploads = new Set<string>();

// Restrict simultaneous uploads to reduce memory usage.
function limitConcurrentUploads(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): void {
  const userId = req.userId!;

  if (
    activeUploads.has(userId) ||
    activeUploads.size >= MAX_CONCURRENT_UPLOADS
  ) {
    res.status(429).json({
      success: false,
      message:
        "Another upload is in progress. Please try again shortly.",
    });
    return;
  }

  activeUploads.add(userId);

  const release = () => {
    activeUploads.delete(userId);
  };

  res.once("finish", release);
  res.once("close", release);

  next();
}

// Handle database and Cloudinary errors consistently.
function handleMediaError(
  res: Response,
  error: unknown,
): void {
  console.error("Media API error:", error);

  if (error instanceof CloudinaryServiceError) {
    res.status(502).json({
      success: false,
      message: error.message,
    });
    return;
  }

  res.status(500).json({
    success: false,
    message: "Unable to complete the media operation",
  });
}

// Validate route IDs and verify visible project ownership.
async function requireProjectOwner(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const parsed = mediaIdSchema.safeParse(req.params.id);

  if (!parsed.success) {
    res.status(400).json({
      success: false,
      message: "Invalid project ID",
    });
    return;
  }

  try {
    const project = await prisma.project.findUnique({
      where: {
        id: parsed.data,
        isHidden: false,
      },
      select: {
        ownerId: true,
      },
    });

    if (!project) {
      res.status(404).json({
        success: false,
        message: "Project not found",
      });
      return;
    }

    if (project.ownerId !== req.userId) {
      res.status(403).json({
        success: false,
        message: "Only the project owner can manage project media",
      });
      return;
    }

    next();
  } catch (error) {
    handleMediaError(res, error);
  }
}

const protectedRoute = [
  authenticate,
  requireVerifiedEmail,
];

// ======================================================
// 1. Upload or replace profile picture
// ======================================================

router.post(
  "/users/me/profile-image",
  ...protectedRoute,
  limitConcurrentUploads,
  uploadImage,
  async (req: AuthenticatedRequest, res: Response) => {
    try {
      const user = await prisma.user.findUnique({
        where: {
          id: req.userId!,
          isSuspended: false,
        },
        select: {
          id: true,
          profileImagePublicId: true,
        },
      });

      if (!user) {
        res.status(404).json({
          success: false,
          message: "User not found",
        });
        return;
      }

      const uploaded = await uploadMedia(
        req.file!.buffer,
        req.validatedMedia!,
        "profile",
      );

      let updatedCount: number;

      try {
        const result = await prisma.user.updateMany({
          where: {
            id: user.id,
            isSuspended: false,
            profileImagePublicId:
              user.profileImagePublicId,
          },
          data: {
            profileImageUrl: uploaded.url,
            profileImagePublicId: uploaded.publicId,
          },
        });

        updatedCount = result.count;
      } catch (error) {
        await deleteMediaSafely(uploaded.publicId);
        throw error;
      }

      if (updatedCount === 0) {
        await deleteMediaSafely(uploaded.publicId);

        res.status(409).json({
          success: false,
          message:
            "Profile picture changed or account unavailable. Please try again.",
        });
        return;
      }

      await deleteMediaSafely(
        user.profileImagePublicId,
      );

      res.status(200).json({
        success: true,
        message: "Profile picture updated successfully",
        data: {
          profileImageUrl: uploaded.url,
        },
      });
    } catch (error) {
      handleMediaError(res, error);
    }
  },
);

// ======================================================
// 2. Remove profile picture
// ======================================================

router.delete(
  "/users/me/profile-image",
  ...protectedRoute,
  async (req: AuthenticatedRequest, res: Response) => {
    try {
      const user = await prisma.user.findUnique({
        where: {
          id: req.userId!,
          isSuspended: false,
        },
        select: {
          id: true,
          profileImagePublicId: true,
        },
      });

      if (!user) {
        res.status(404).json({
          success: false,
          message: "User not found",
        });
        return;
      }

      const result = await prisma.user.updateMany({
        where: {
          id: user.id,
          isSuspended: false,
          profileImagePublicId:
            user.profileImagePublicId,
        },
        data: {
          profileImageUrl: null,
          profileImagePublicId: null,
        },
      });

      if (result.count === 0) {
        res.status(409).json({
          success: false,
          message:
            "Profile picture changed or account unavailable. Please try again.",
        });
        return;
      }

      await deleteMediaSafely(
        user.profileImagePublicId,
      );

      res.status(200).json({
        success: true,
        message: "Profile picture removed successfully",
        data: {
          profileImageUrl: null,
        },
      });
    } catch (error) {
      handleMediaError(res, error);
    }
  },
);

// ======================================================
// 3. Upload or replace project cover image
// ======================================================

router.post(
  "/projects/:id/cover-image",
  ...protectedRoute,
  requireVisibleProject,
  requireProjectOwner,
  limitConcurrentUploads,
  uploadImage,
  async (req: AuthenticatedRequest, res: Response) => {
    try {
      const projectId = mediaIdSchema.parse(req.params.id);

      const project = await prisma.project.findFirst({
        where: {
          id: projectId,
          ownerId: req.userId!,
          isHidden: false,
        },
        select: {
          id: true,
          coverImagePublicId: true,
        },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const uploaded = await uploadMedia(
        req.file!.buffer,
        req.validatedMedia!,
        "project-cover",
      );

      let updatedCount: number;

      try {
        const result = await prisma.project.updateMany({
          where: {
            id: project.id,
            ownerId: req.userId!,
            isHidden: false,
            coverImagePublicId:
              project.coverImagePublicId,
          },
          data: {
            coverImageUrl: uploaded.url,
            coverImagePublicId: uploaded.publicId,
          },
        });

        updatedCount = result.count;
      } catch (error) {
        await deleteMediaSafely(uploaded.publicId);
        throw error;
      }

      if (updatedCount === 0) {
        await deleteMediaSafely(uploaded.publicId);

        res.status(409).json({
          success: false,
          message:
            "Project changed or became unavailable during upload. Please try again.",
        });
        return;
      }

      await deleteMediaSafely(
        project.coverImagePublicId,
      );

      res.status(200).json({
        success: true,
        message: "Project cover updated successfully",
        data: {
          coverImageUrl: uploaded.url,
        },
      });
    } catch (error) {
      handleMediaError(res, error);
    }
  },
);

// ======================================================
// 4. Remove project cover image
// ======================================================

router.delete(
  "/projects/:id/cover-image",
  ...protectedRoute,
  requireVisibleProject,
  requireProjectOwner,
  async (req: AuthenticatedRequest, res: Response) => {
    try {
      const projectId = mediaIdSchema.parse(req.params.id);

      const project = await prisma.project.findFirst({
        where: {
          id: projectId,
          ownerId: req.userId!,
          isHidden: false,
        },
        select: {
          id: true,
          coverImagePublicId: true,
        },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const result = await prisma.project.updateMany({
        where: {
          id: project.id,
          ownerId: req.userId!,
          isHidden: false,
          coverImagePublicId:
            project.coverImagePublicId,
        },
        data: {
          coverImageUrl: null,
          coverImagePublicId: null,
        },
      });

      if (result.count === 0) {
        res.status(409).json({
          success: false,
          message:
            "Project changed or became unavailable. Please try again.",
        });
        return;
      }

      await deleteMediaSafely(
        project.coverImagePublicId,
      );

      res.status(200).json({
        success: true,
        message: "Project cover removed successfully",
        data: {
          coverImageUrl: null,
        },
      });
    } catch (error) {
      handleMediaError(res, error);
    }
  },
);

// Public attachment metadata returned to clients.
const attachmentSelect = {
  id: true,
  projectId: true,
  fileName: true,
  fileUrl: true,
  mimeType: true,
  resourceType: true,
  sizeBytes: true,
  createdAt: true,
} as const;

// ======================================================
// 5. Upload a project attachment
// ======================================================

router.post(
  "/projects/:id/attachments",
  ...protectedRoute,
  requireVisibleProject,
  requireProjectOwner,
  limitConcurrentUploads,
  uploadAttachment,
  async (req: AuthenticatedRequest, res: Response) => {
    try {
      const projectId = mediaIdSchema.parse(req.params.id);

      const count = await prisma.projectAttachment.count({
        where: {
          projectId,
        },
      });

      if (count >= MAX_PROJECT_ATTACHMENTS) {
        res.status(409).json({
          success: false,
          message: "A project can have at most 10 attachments",
        });
        return;
      }

      const uploaded = await uploadMedia(
        req.file!.buffer,
        req.validatedMedia!,
        "project-attachment",
      );

      let attachment;

      try {
        attachment = await prisma.$transaction(async (tx) => {
          // Serialize attachment creation with project
          // deletion and administrative visibility changes.
          const projects = await tx.$queryRaw<
            { id: string; ownerId: string }[]
          >`
            SELECT id, ownerId
            FROM Project
            WHERE id = ${projectId}
              AND isHidden = FALSE
            FOR UPDATE
          `;

          if (
            projects.length === 0 ||
            projects[0].ownerId !== req.userId
          ) {
            return null;
          }

          const currentCount =
            await tx.projectAttachment.count({
              where: {
                projectId,
              },
            });

          if (currentCount >= MAX_PROJECT_ATTACHMENTS) {
            return null;
          }

          return tx.projectAttachment.create({
            data: {
              projectId,
              fileName: uploaded.fileName,
              fileUrl: uploaded.url,
              publicId: uploaded.publicId,
              mimeType: uploaded.mimeType,
              resourceType: uploaded.resourceType,
              sizeBytes: uploaded.sizeBytes,
            },
            select: attachmentSelect,
          });
        });
      } catch (error) {
        await deleteMediaSafely(
          uploaded.publicId,
          uploaded.resourceType,
        );
        throw error;
      }

      if (!attachment) {
        await deleteMediaSafely(
          uploaded.publicId,
          uploaded.resourceType,
        );

        res.status(409).json({
          success: false,
          message:
            "Project unavailable or attachment limit reached",
        });
        return;
      }

      res.status(201).json({
        success: true,
        message: "Attachment uploaded successfully",
        data: {
          attachment,
        },
      });
    } catch (error) {
      handleMediaError(res, error);
    }
  },
);

// ======================================================
// 6. Retrieve visible project attachments
// ======================================================

router.get(
  "/projects/:id/attachments",
  ...protectedRoute,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res: Response) => {
    const parsed = mediaIdSchema.safeParse(req.params.id);

    if (!parsed.success) {
      res.status(400).json({
        success: false,
        message: "Invalid project ID",
      });
      return;
    }

    try {
      const project = await prisma.project.findUnique({
        where: {
          id: parsed.data,
          isHidden: false,
        },
        select: {
          id: true,
          attachments: {
            select: attachmentSelect,
            orderBy: [
              { createdAt: "desc" },
              { id: "desc" },
            ],
          },
        },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      res.status(200).json({
        success: true,
        data: {
          attachments: project.attachments,
          totalAttachments: project.attachments.length,
        },
      });
    } catch (error) {
      handleMediaError(res, error);
    }
  },
);

// ======================================================
// 7. Delete a visible project attachment
// ======================================================

router.delete(
  "/projects/:id/attachments/:attachmentId",
  ...protectedRoute,
  requireVisibleProject,
  requireProjectOwner,
  async (req: AuthenticatedRequest, res: Response) => {
    const parsed = mediaIdSchema.safeParse(
      req.params.attachmentId,
    );

    if (!parsed.success) {
      res.status(400).json({
        success: false,
        message: "Invalid attachment ID",
      });
      return;
    }

    try {
      const projectId = mediaIdSchema.parse(req.params.id);

      const operation = await prisma.$transaction(
        async (tx) => {
          // Prevent concurrent project hiding while
          // removing an attachment.
          const projects = await tx.$queryRaw<
            { id: string; ownerId: string }[]
          >`
            SELECT id, ownerId
            FROM Project
            WHERE id = ${projectId}
              AND isHidden = FALSE
            FOR UPDATE
          `;

          if (
            projects.length === 0 ||
            projects[0].ownerId !== req.userId
          ) {
            return {
              status: "NOT_FOUND",
            } as const;
          }

          const attachment =
            await tx.projectAttachment.findFirst({
              where: {
                id: parsed.data,
                projectId,
                project: {
                  ownerId: req.userId!,
                  isHidden: false,
                },
              },
            });

          if (!attachment) {
            return {
              status: "NOT_FOUND",
            } as const;
          }

          if (
            attachment.resourceType !== "image" &&
            attachment.resourceType !== "raw"
          ) {
            return {
              status: "INVALID_RESOURCE_TYPE",
            } as const;
          }

          const result =
            await tx.projectAttachment.deleteMany({
              where: {
                id: attachment.id,
                projectId,
                project: {
                  ownerId: req.userId!,
                  isHidden: false,
                },
              },
            });

          if (result.count === 0) {
            return {
              status: "NOT_FOUND",
            } as const;
          }

          return {
            status: "DELETED",
            attachment,
          } as const;
        },
      );

      if (operation.status === "NOT_FOUND") {
        res.status(404).json({
          success: false,
          message: "Attachment not found",
        });
        return;
      }

      if (operation.status === "INVALID_RESOURCE_TYPE") {
        res.status(500).json({
          success: false,
          message: "Invalid stored media resource type",
        });
        return;
      }

      // Delete cloud media only after the database
      // transaction has successfully committed.
      await deleteMediaSafely(
        operation.attachment.publicId,
        operation.attachment.resourceType as MediaResourceType,
      );

      res.status(200).json({
        success: true,
        message: "Attachment deleted successfully",
        data: {
          attachmentId: operation.attachment.id,
        },
      });
    } catch (error) {
      handleMediaError(res, error);
    }
  },
);

export default router;