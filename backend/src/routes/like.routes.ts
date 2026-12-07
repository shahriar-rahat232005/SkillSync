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

import { getIO } from "../sockets/socket";
import { getProjectRoom } from "../sockets/project.socket";

import {
  createActivityNotification,
  publishActivityNotification,
} from "../services/notification.service";

const router = Router();

// Notify connected users about changes to project likes.
function emitLikeUpdate(projectId: string): void {
  try {
    getIO()
      .to(getProjectRoom(projectId))
      .emit("project:likes:changed", {
        projectId,
      });
  } catch (error) {
    console.error("Failed to emit like update:", error);
  }
}

// 1. Like a visible project.
router.post(
  "/projects/:id/like",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const userId = req.userId!;

      const project = await prisma.project.findUnique({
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
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const result = await prisma.$transaction(
        async (tx) => {
          // Lock the project to prevent a concurrent
          // visibility change during the like operation.
          await tx.$queryRaw`
            SELECT id
            FROM Project
            WHERE id = ${projectId}
            FOR UPDATE
          `;

          const visibleProject =
            await tx.project.findUnique({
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

          if (!visibleProject) {
            return null;
          }

          const like = await tx.like.create({
            data: {
              userId,
              projectId,
            },
          });

          const totalLikes = await tx.like.count({
            where: { projectId },
          });

          const actor = await tx.user.findUniqueOrThrow({
            where: { id: userId },
            select: { fullName: true },
          });

          const notification =
            await createActivityNotification(tx, {
              type: "PROJECT_LIKE",
              title: "New project like",
              content:
                `${actor.fullName} liked your project ${visibleProject.title}.`,
              recipientId: visibleProject.ownerId,
              actorId: userId,
              projectId,
            });

          return {
            like,
            totalLikes,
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

      emitLikeUpdate(projectId);

      publishActivityNotification(result.notification);

      res.status(201).json({
        success: true,
        message: "Project liked successfully",
        data: {
          like: result.like,
          isLiked: true,
          totalLikes: result.totalLikes,
        },
      });
    } catch (error) {
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "P2002"
      ) {
        res.status(409).json({
          success: false,
          message: "You have already liked this project",
        });
        return;
      }

      console.error("Create like error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while liking the project",
      });
    }
  },
);

// 2. Unlike a visible project.
router.delete(
  "/projects/:id/like",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const userId = req.userId!;

      const operation = await prisma.$transaction(
        async (tx) => {
          // Prevent concurrent moderation changes.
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
            },
          });

          if (!project) {
            return null;
          }

          const result = await tx.like.deleteMany({
            where: {
              userId,
              projectId,
            },
          });

          const totalLikes = await tx.like.count({
            where: { projectId },
          });

          return {
            result,
            totalLikes,
          };
        },
      );

      if (!operation) {
        res.status(404).json({
          success: false,
          code: "PROJECT_NOT_FOUND",
          message: "Project not found",
        });
        return;
      }

      if (operation.result.count === 0) {
        res.status(404).json({
          success: false,
          message: "Like not found",
        });
        return;
      }

      emitLikeUpdate(projectId);

      res.status(200).json({
        success: true,
        message: "Project unliked successfully",
        data: {
          isLiked: false,
          totalLikes: operation.totalLikes,
        },
      });
    } catch (error) {
      console.error("Remove like error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while unliking the project",
      });
    }
  },
);

// 3. Get the current user's like status
// and total likes for a visible project.
router.get(
  "/projects/:id/like",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const userId = req.userId!;

      const result = await prisma.$transaction(
        async (tx) => {
          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
            select: {
              id: true,
            },
          });

          if (!project) {
            return null;
          }

          const like = await tx.like.findUnique({
            where: {
              userId_projectId: {
                userId,
                projectId,
              },
            },
          });

          const totalLikes = await tx.like.count({
            where: { projectId },
          });

          return {
            isLiked: like !== null,
            totalLikes,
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
        message: "Like status retrieved successfully",
        data: {
          isLiked: result.isLiked,
          totalLikes: result.totalLikes,
        },
      });
    } catch (error) {
      console.error("Get like status error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while retrieving like status",
      });
    }
  },
);

export default router;