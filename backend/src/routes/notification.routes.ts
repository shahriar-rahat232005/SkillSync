import { Router } from "express";
import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  notificationIdSchema,
  notificationPaginationSchema,
} from "../validators/notification.validator";

import {
  emitNotificationChanged,
} from "../sockets/chat.socket";

const router = Router();

// Include only the information needed by the notification UI.
const notificationInclude = {
  actor: {
    select: {
      id: true,
      fullName: true,
      username: true,
    },
  },
  project: {
    select: {
      id: true,
      title: true,
      status: true,
    },
  },
  conversation: {
    select: {
      id: true,
    },
  },
} as const;

// 1. Retrieve notifications with pagination.
router.get(
  "/notifications",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        notificationPaginationSchema.safeParse(req.query);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid notification parameters",
        });
        return;
      }

      const userId = req.userId!;
      const { page, limit, unreadOnly } = validation.data;

      const where = {
        recipientId: userId,
        ...(unreadOnly ? { readAt: null } : {}),
      };

      const [
        notifications,
        totalNotifications,
        unreadCount,
      ] = await prisma.$transaction([
        prisma.notification.findMany({
          where,
          include: notificationInclude,
          orderBy: [
            { createdAt: "desc" },
            { id: "desc" },
          ],
          skip: (page - 1) * limit,
          take: limit,
        }),

        prisma.notification.count({
          where,
        }),

        prisma.notification.count({
          where: {
            recipientId: userId,
            readAt: null,
          },
        }),
      ]);

      res.status(200).json({
        success: true,
        message: "Notifications retrieved successfully",
        data: {
          notifications,
          unreadCount,
          pagination: {
            currentPage: page,
            pageSize: limit,
            totalNotifications,
            totalPages: Math.ceil(
              totalNotifications / limit,
            ),
          },
        },
      });
    } catch (error) {
      console.error("Get notifications error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to retrieve notifications",
      });
    }
  },
);

// 2. Retrieve the total unread notification count.
router.get(
  "/notifications/unread-count",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const unreadCount =
        await prisma.notification.count({
          where: {
            recipientId: req.userId!,
            readAt: null,
          },
        });

      res.status(200).json({
        success: true,
        data: {
          unreadCount,
        },
      });
    } catch (error) {
      console.error(
        "Unread notification count error:",
        error,
      );

      res.status(500).json({
        success: false,
        message: "Unable to retrieve unread count",
      });
    }
  },
);

// 3. Mark all notifications as read.
router.patch(
  "/notifications/read-all",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const userId = req.userId!;
      const readAt = new Date();

      const result =
        await prisma.notification.updateMany({
          where: {
            recipientId: userId,
            readAt: null,
          },
          data: {
            readAt,
          },
        });

      if (result.count > 0) {
        emitNotificationChanged(userId);
      }

      res.status(200).json({
        success: true,
        message: "Notifications marked as read",
        data: {
          updatedCount: result.count,
          readAt,
        },
      });
    } catch (error) {
      console.error(
        "Mark all notifications read error:",
        error,
      );

      res.status(500).json({
        success: false,
        message: "Unable to mark notifications as read",
      });
    }
  },
);

// 4. Mark an individual notification as read.
router.patch(
  "/notifications/:id/read",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        notificationIdSchema.safeParse(req.params.id);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid notification ID",
        });
        return;
      }

      const notificationId = validation.data;
      const userId = req.userId!;

      const result = await prisma.$transaction(
        async (tx) => {
          const updated =
            await tx.notification.updateMany({
              where: {
                id: notificationId,
                recipientId: userId,
                readAt: null,
              },
              data: {
                readAt: new Date(),
              },
            });

          const notification =
            await tx.notification.findFirst({
              where: {
                id: notificationId,
                recipientId: userId,
              },
              include: notificationInclude,
            });

          return {
            notification,
            updatedCount: updated.count,
          };
        },
      );

      if (!result.notification) {
        res.status(404).json({
          success: false,
          message: "Notification not found",
        });
        return;
      }

      if (result.updatedCount > 0) {
        emitNotificationChanged(userId);
      }

      res.status(200).json({
        success: true,
        message: "Notification marked as read",
        data: {
          notification: result.notification,
        },
      });
    } catch (error) {
      console.error(
        "Mark notification read error:",
        error,
      );

      res.status(500).json({
        success: false,
        message: "Unable to mark notification as read",
      });
    }
  },
);

// 5. Delete an individual notification.
router.delete(
  "/notifications/:id",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        notificationIdSchema.safeParse(req.params.id);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid notification ID",
        });
        return;
      }

      const notificationId = validation.data;
      const userId = req.userId!;

      const result =
        await prisma.notification.deleteMany({
          where: {
            id: notificationId,
            recipientId: userId,
          },
        });

      if (result.count === 0) {
        res.status(404).json({
          success: false,
          message: "Notification not found",
        });
        return;
      }

      emitNotificationChanged(userId);

      res.status(200).json({
        success: true,
        message: "Notification deleted successfully",
        data: {
          notificationId,
        },
      });
    } catch (error) {
      console.error("Delete notification error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to delete notification",
      });
    }
  },
);

export default router;