import { Router } from "express";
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
  createCommentSchema,
  updateCommentSchema,
  commentPaginationSchema,
} from "../validators/comment.validator";

import { getIO } from "../sockets/socket";
import { getProjectRoom } from "../sockets/project.socket";

import {
  createActivityNotification,
  publishActivityNotification,
} from "../services/notification.service";

const router = Router();

// Public information about the comment author.
const commentUserSelect = {
  id: true,
  fullName: true,
  username: true,
} as const;

// Notify connected users about changes to project comments.
function emitCommentUpdate(projectId: string): void {
  try {
    getIO()
      .to(getProjectRoom(projectId))
      .emit("project:comments:changed", {
        projectId,
      });
  } catch (error) {
    console.error("Failed to emit comment update:", error);
  }
}

// 1. Add a comment to a visible project.
router.post(
  "/projects/:id/comments",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const userId = req.userId!;

      const validation =
        createCommentSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message:
            validation.error.issues[0]?.message ??
            "Invalid comment content",
        });
        return;
      }

      const result = await prisma.$transaction(
        async (tx) => {
          await tx.$queryRaw`
            SELECT id
            FROM Project
            WHERE id = ${projectId}
            FOR UPDATE
          `;

          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
            select: {
              id: true,
              ownerId: true,
              title: true,
            },
          });

          if (!project) {
            return null;
          }

          const comment = await tx.comment.create({
            data: {
              content: validation.data.content,
              userId,
              projectId,
            },
            include: {
              user: {
                select: commentUserSelect,
              },
            },
          });

          const totalComments = await tx.comment.count({
            where: { projectId },
          });

          const notification =
            await createActivityNotification(tx, {
              type: "PROJECT_COMMENT",
              title: "New project comment",
              content:
                `${comment.user.fullName} commented on your project ${project.title}.`,
              recipientId: project.ownerId,
              actorId: userId,
              projectId,
            });

          return {
            comment,
            totalComments,
            notification,
          };
        },
      );

      if (!result) {
        res.status(404).json({
          success: false,
          code: "PROJECT_NOT_FOUND",
          message: "Project not found",
        });
        return;
      }

      emitCommentUpdate(projectId);
      publishActivityNotification(result.notification);

      res.status(201).json({
        success: true,
        message: "Comment added successfully",
        data: {
          comment: result.comment,
          totalComments: result.totalComments,
        },
      });
    } catch (error) {
      console.error("Create comment error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while adding the comment",
      });
    }
  },
);

// 2. Get comments for a visible project.
router.get(
  "/projects/:id/comments",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;

      const validation =
        commentPaginationSchema.safeParse(req.query);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid pagination parameters",
        });
        return;
      }

      const { page, limit } = validation.data;
      const skip = (page - 1) * limit;

      if (!Number.isSafeInteger(skip)) {
        res.status(400).json({
          success: false,
          message: "Invalid page number",
        });
        return;
      }

      const result = await prisma.$transaction(
        async (tx) => {
          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
            select: { id: true },
          });

          if (!project) {
            return null;
          }

          const comments = await tx.comment.findMany({
            where: { projectId },
            include: {
              user: {
                select: commentUserSelect,
              },
            },
            orderBy: [
              { createdAt: "desc" },
              { id: "desc" },
            ],
            skip,
            take: limit,
          });

          const totalComments = await tx.comment.count({
            where: { projectId },
          });

          return {
            comments,
            totalComments,
          };
        },
      );

      if (!result) {
        res.status(404).json({
          success: false,
          code: "PROJECT_NOT_FOUND",
          message: "Project not found",
        });
        return;
      }

      res.status(200).json({
        success: true,
        message: "Comments retrieved successfully",
        data: {
          comments: result.comments,
          pagination: {
            page,
            limit,
            totalComments: result.totalComments,
            totalPages: Math.ceil(
              result.totalComments / limit,
            ),
          },
        },
      });
    } catch (error) {
      console.error("Get comments error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while retrieving comments",
      });
    }
  },
);

// 3. Edit an existing comment on a visible project.
router.patch(
  "/projects/:id/comments/:commentId",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const commentId = req.params.commentId as string;
      const userId = req.userId!;

      const validation =
        updateCommentSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message:
            validation.error.issues[0]?.message ??
            "Invalid comment content",
        });
        return;
      }

      const result = await prisma.$transaction(
        async (tx) => {
          await tx.$queryRaw`
            SELECT id
            FROM Project
            WHERE id = ${projectId}
            FOR UPDATE
          `;

          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
            select: { id: true },
          });

          if (!project) {
            return {
              status: "PROJECT_NOT_FOUND",
            } as const;
          }

          const existingComment =
            await tx.comment.findFirst({
              where: {
                id: commentId,
                projectId,
              },
            });

          if (!existingComment) {
            return {
              status: "COMMENT_NOT_FOUND",
            } as const;
          }

          if (existingComment.userId !== userId) {
            return {
              status: "FORBIDDEN",
            } as const;
          }

          const comment = await tx.comment.update({
            where: {
              id: commentId,
              projectId,
              userId,
            },
            data: {
              content: validation.data.content,
            },
            include: {
              user: {
                select: commentUserSelect,
              },
            },
          });

          return {
            status: "UPDATED",
            comment,
          } as const;
        },
      );

      if (result.status === "PROJECT_NOT_FOUND") {
        res.status(404).json({
          success: false,
          code: "PROJECT_NOT_FOUND",
          message: "Project not found",
        });
        return;
      }

      if (result.status === "COMMENT_NOT_FOUND") {
        res.status(404).json({
          success: false,
          message: "Comment not found",
        });
        return;
      }

      if (result.status === "FORBIDDEN") {
        res.status(403).json({
          success: false,
          message: "You can only edit your own comments",
        });
        return;
      }

      emitCommentUpdate(projectId);

      res.status(200).json({
        success: true,
        message: "Comment updated successfully",
        data: {
          comment: result.comment,
        },
      });
    } catch (error) {
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "P2025"
      ) {
        res.status(404).json({
          success: false,
          message: "Comment not found",
        });
        return;
      }

      console.error("Update comment error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while updating the comment",
      });
    }
  },
);

// 4. Delete an existing comment from a visible project.
router.delete(
  "/projects/:id/comments/:commentId",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const commentId = req.params.commentId as string;
      const userId = req.userId!;

      const result = await prisma.$transaction(
        async (tx) => {
          await tx.$queryRaw`
            SELECT id
            FROM Project
            WHERE id = ${projectId}
            FOR UPDATE
          `;

          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
            select: { id: true },
          });

          if (!project) {
            return {
              status: "PROJECT_NOT_FOUND",
            } as const;
          }

          const existingComment =
            await tx.comment.findFirst({
              where: {
                id: commentId,
                projectId,
              },
            });

          if (!existingComment) {
            return {
              status: "COMMENT_NOT_FOUND",
            } as const;
          }

          if (existingComment.userId !== userId) {
            return {
              status: "FORBIDDEN",
            } as const;
          }

          await tx.comment.delete({
            where: {
              id: commentId,
              projectId,
              userId,
            },
          });

          const totalComments = await tx.comment.count({
            where: { projectId },
          });

          return {
            status: "DELETED",
            totalComments,
          } as const;
        },
      );

      if (result.status === "PROJECT_NOT_FOUND") {
        res.status(404).json({
          success: false,
          code: "PROJECT_NOT_FOUND",
          message: "Project not found",
        });
        return;
      }

      if (result.status === "COMMENT_NOT_FOUND") {
        res.status(404).json({
          success: false,
          message: "Comment not found",
        });
        return;
      }

      if (result.status === "FORBIDDEN") {
        res.status(403).json({
          success: false,
          message: "You can only delete your own comments",
        });
        return;
      }

      emitCommentUpdate(projectId);

      res.status(200).json({
        success: true,
        message: "Comment deleted successfully",
        data: {
          commentId,
          totalComments: result.totalComments,
        },
      });
    } catch (error) {
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "P2025"
      ) {
        res.status(404).json({
          success: false,
          message: "Comment not found",
        });
        return;
      }

      console.error("Delete comment error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while deleting the comment",
      });
    }
  },
);

export default router;