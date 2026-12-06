import { Router } from "express";
import { prisma } from "../lib/prisma";
import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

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

// 1. Add a comment to a project.
router.post(
  "/projects/:id/comments",
  authenticate,
  requireVerifiedEmail,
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

      const project = await prisma.project.findUnique({
        where: { id: projectId },
        select: {
          id: true,
          ownerId: true,
          title: true,
        },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const { comment, totalComments, notification } =
        await prisma.$transaction(async (tx) => {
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
        });

      emitCommentUpdate(projectId);
      publishActivityNotification(notification);

      res.status(201).json({
        success: true,
        message: "Comment added successfully",
        data: {
          comment,
          totalComments,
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

// 2. Get comments for a project.
router.get(
  "/projects/:id/comments",
  authenticate,
  requireVerifiedEmail,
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

      const project = await prisma.project.findUnique({
        where: { id: projectId },
        select: { id: true },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const [comments, totalComments] =
        await prisma.$transaction([
          prisma.comment.findMany({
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
          }),

          prisma.comment.count({
            where: { projectId },
          }),
        ]);

      res.status(200).json({
        success: true,
        message: "Comments retrieved successfully",
        data: {
          comments,
          pagination: {
            page,
            limit,
            totalComments,
            totalPages: Math.ceil(totalComments / limit),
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

// 3. Edit an existing comment.
router.patch(
  "/projects/:id/comments/:commentId",
  authenticate,
  requireVerifiedEmail,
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

      const existingComment =
        await prisma.comment.findFirst({
          where: {
            id: commentId,
            projectId,
          },
        });

      if (!existingComment) {
        res.status(404).json({
          success: false,
          message: "Comment not found",
        });
        return;
      }

      if (existingComment.userId !== userId) {
        res.status(403).json({
          success: false,
          message: "You can only edit your own comments",
        });
        return;
      }

      const comment = await prisma.comment.update({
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

      emitCommentUpdate(projectId);

      res.status(200).json({
        success: true,
        message: "Comment updated successfully",
        data: {
          comment,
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

// 4. Delete an existing comment.
router.delete(
  "/projects/:id/comments/:commentId",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const commentId = req.params.commentId as string;
      const userId = req.userId!;

      const existingComment =
        await prisma.comment.findFirst({
          where: {
            id: commentId,
            projectId,
          },
        });

      if (!existingComment) {
        res.status(404).json({
          success: false,
          message: "Comment not found",
        });
        return;
      }

      if (existingComment.userId !== userId) {
        res.status(403).json({
          success: false,
          message: "You can only delete your own comments",
        });
        return;
      }

      const totalComments =
        await prisma.$transaction(async (tx) => {
          await tx.comment.delete({
            where: {
              id: commentId,
              projectId,
              userId,
            },
          });

          return tx.comment.count({
            where: { projectId },
          });
        });

      emitCommentUpdate(projectId);

      res.status(200).json({
        success: true,
        message: "Comment deleted successfully",
        data: {
          commentId,
          totalComments,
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