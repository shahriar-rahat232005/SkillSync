import { Router } from "express";
import { z } from "zod";

import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requireAdmin,
} from "../middleware/admin.middleware";

import {
  createRateLimiter,
} from "../middleware/rate-limit.middleware";

import {
  disconnectUserSockets,
  getIO,
} from "../sockets/socket";

import {
  getProjectRoom,
} from "../sockets/project.socket";

const router = Router();

const idSchema = z.string().trim().min(1).max(191);

const moderationSchema = z.object({
  active: z.boolean(),
  reason: z.string().trim().min(3).max(1000),
}).strict();

const paginationSchema = z.object({
  page: z.coerce.number().int().min(1).max(10000).default(1),
  limit: z.coerce.number().int().min(1).max(50).default(10),
}).strict();

router.use((_req, res, next) => {
  res.setHeader("Cache-Control", "no-store");
  next();
});

router.use(
  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 120,
    keyType: "ip",
  }),
  authenticate,
  requireVerifiedEmail,
  requireAdmin,
  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 60,
    keyType: "user",
  }),
);

// ======================================================
// Suspend or reactivate a regular user.
// ======================================================

router.patch(
  "/users/:id/suspension",
  async (req: AuthenticatedRequest, res) => {
    const idResult = idSchema.safeParse(req.params.id);
    const bodyResult = moderationSchema.safeParse(req.body);

    if (!idResult.success || !bodyResult.success) {
      res.status(400).json({
        success: false,
        code: "MODERATION_VALIDATION_ERROR",
        message: "A valid user ID, active flag and reason are required.",
      });

      return;
    }

    const userId = idResult.data;
    const adminId = req.userId!;
    const { active, reason } = bodyResult.data;

    if (userId === adminId) {
      res.status(403).json({
        success: false,
        code: "SELF_MODERATION_FORBIDDEN",
        message: "You cannot suspend your own account.",
      });

      return;
    }

    try {
      const result = await prisma.$transaction(
        async (tx) => {
          const user = await tx.user.findUnique({
            where: { id: userId },
            select: {
              id: true,
              role: true,
              isSuspended: true,
            },
          });

          if (!user) {
            return { status: "NOT_FOUND" } as const;
          }

          if (user.role === "ADMIN") {
            return { status: "PROTECTED" } as const;
          }

          if (user.isSuspended === active) {
            return { status: "UNCHANGED" } as const;
          }

          const updated = await tx.user.updateMany({
            where: {
              id: userId,
              role: "USER",
              isSuspended: !active,
            },
            data: {
              isSuspended: active,
              suspensionReason: active ? reason : null,
              suspendedAt: active ? new Date() : null,
            },
          });

          if (updated.count !== 1) {
            return { status: "CONFLICT" } as const;
          }

          await tx.moderationLog.create({
            data: {
              adminId,
              targetId: userId,
              action: active
                ? "SUSPEND_USER"
                : "RESTORE_USER",
              reason,
            },
          });

          const updatedUser = await tx.user.findUniqueOrThrow({
            where: { id: userId },
            select: {
              id: true,
              fullName: true,
              username: true,
              role: true,
              isSuspended: true,
              suspensionReason: true,
              suspendedAt: true,
              updatedAt: true,
            },
          });

          return {
            status: "UPDATED",
            user: updatedUser,
          } as const;
        },
      );

      if (result.status === "NOT_FOUND") {
        res.status(404).json({
          success: false,
          code: "USER_NOT_FOUND",
          message: "User account not found.",
        });

        return;
      }

      if (result.status === "PROTECTED") {
        res.status(403).json({
          success: false,
          code: "ADMIN_ACCOUNT_PROTECTED",
          message: "Administrator accounts cannot be suspended.",
        });

        return;
      }

      if (result.status !== "UPDATED") {
        res.status(409).json({
          success: false,
          code: "MODERATION_STATE_CONFLICT",
          message: "The account is already in the requested state or has changed.",
        });

        return;
      }

      if (active) {
        disconnectUserSockets(
          userId,
          "ACCOUNT_SUSPENDED",
          "Your account has been suspended. Please contact an administrator.",
        );
      }

      res.status(200).json({
        success: true,
        message: active
          ? "User suspended successfully."
          : "User reactivated successfully.",
        data: {
          user: result.user,
        },
      });
    } catch (error) {
      console.error("User moderation error:", error);

      res.status(500).json({
        success: false,
        code: "USER_MODERATION_ERROR",
        message: "Unable to update account suspension.",
      });
    }
  },
);

// ======================================================
// Hide or restore a project.
// ======================================================

router.patch(
  "/projects/:id/visibility",
  async (req: AuthenticatedRequest, res) => {
    const idResult = idSchema.safeParse(req.params.id);
    const bodyResult = moderationSchema.safeParse(req.body);

    if (!idResult.success || !bodyResult.success) {
      res.status(400).json({
        success: false,
        code: "MODERATION_VALIDATION_ERROR",
        message: "A valid project ID, active flag and reason are required.",
      });

      return;
    }

    const projectId = idResult.data;
    const adminId = req.userId!;
    const { active, reason } = bodyResult.data;

    try {
      const result = await prisma.$transaction(
        async (tx) => {
          const project = await tx.project.findUnique({
            where: { id: projectId },
            select: {
              id: true,
              isHidden: true,
            },
          });

          if (!project) {
            return { status: "NOT_FOUND" } as const;
          }

          if (project.isHidden === active) {
            return { status: "UNCHANGED" } as const;
          }

          const updated = await tx.project.updateMany({
            where: {
              id: projectId,
              isHidden: !active,
            },
            data: {
              isHidden: active,
              moderationReason: active ? reason : null,
              hiddenAt: active ? new Date() : null,
            },
          });

          if (updated.count !== 1) {
            return { status: "CONFLICT" } as const;
          }

          await tx.moderationLog.create({
            data: {
              adminId,
              targetId: projectId,
              action: active
                ? "HIDE_PROJECT"
                : "RESTORE_PROJECT",
              reason,
            },
          });

          const updatedProject =
            await tx.project.findUniqueOrThrow({
              where: { id: projectId },
              select: {
                id: true,
                title: true,
                status: true,
                isHidden: true,
                moderationReason: true,
                hiddenAt: true,
                updatedAt: true,
              },
            });

          return {
            status: "UPDATED",
            project: updatedProject,
          } as const;
        },
      );

      if (result.status === "NOT_FOUND") {
        res.status(404).json({
          success: false,
          code: "PROJECT_NOT_FOUND",
          message: "Project not found.",
        });

        return;
      }

      if (result.status !== "UPDATED") {
        res.status(409).json({
          success: false,
          code: "MODERATION_STATE_CONFLICT",
          message: "The project is already in the requested state or has changed.",
        });

        return;
      }

      if (active) {
        try {
          const room = getProjectRoom(projectId);

          getIO().in(room).socketsLeave(room);
        } catch (socketError) {
          console.error(
            "Project room removal error:",
            socketError,
          );
        }
      }

      res.status(200).json({
        success: true,
        message: active
          ? "Project hidden successfully."
          : "Project restored successfully.",
        data: {
          project: result.project,
        },
      });
    } catch (error) {
      console.error("Project moderation error:", error);

      res.status(500).json({
        success: false,
        code: "PROJECT_MODERATION_ERROR",
        message: "Unable to update project visibility.",
      });
    }
  },
);

// ======================================================
// Retrieve account moderation status.
// ======================================================

router.get(
  "/users/:id/suspension",
  async (req, res) => {
    const parsed = idSchema.safeParse(req.params.id);

    if (!parsed.success) {
      res.status(400).json({
        success: false,
        message: "Invalid user ID.",
      });

      return;
    }

    try {
      const user = await prisma.user.findUnique({
        where: { id: parsed.data },
        select: {
          id: true,
          fullName: true,
          username: true,
          role: true,
          isSuspended: true,
          suspensionReason: true,
          suspendedAt: true,
        },
      });

      if (!user) {
        res.status(404).json({
          success: false,
          message: "User not found.",
        });

        return;
      }

      res.status(200).json({
        success: true,
        data: { user },
      });
    } catch (error) {
      console.error("Suspension status error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to retrieve suspension status.",
      });
    }
  },
);

// ======================================================
// Retrieve project moderation status.
// ======================================================

router.get(
  "/projects/:id/visibility",
  async (req, res) => {
    const parsed = idSchema.safeParse(req.params.id);

    if (!parsed.success) {
      res.status(400).json({
        success: false,
        message: "Invalid project ID.",
      });

      return;
    }

    try {
      const project = await prisma.project.findUnique({
        where: { id: parsed.data },
        select: {
          id: true,
          title: true,
          status: true,
          isHidden: true,
          moderationReason: true,
          hiddenAt: true,
        },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found.",
        });

        return;
      }

      res.status(200).json({
        success: true,
        data: { project },
      });
    } catch (error) {
      console.error("Project visibility status error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to retrieve project visibility.",
      });
    }
  },
);

// ======================================================
// Retrieve paginated moderation audit logs.
// ======================================================

router.get("/moderation-logs", async (req, res) => {
  const parsed = paginationSchema.safeParse(req.query);

  if (!parsed.success) {
    res.status(400).json({
      success: false,
      message: "Invalid pagination parameters.",
    });

    return;
  }

  const { page, limit } = parsed.data;

  try {
    const [logs, total] = await prisma.$transaction([
      prisma.moderationLog.findMany({
        select: {
          id: true,
          action: true,
          targetId: true,
          reason: true,
          createdAt: true,
          admin: {
            select: {
              id: true,
              fullName: true,
              username: true,
            },
          },
        },
        orderBy: [
          { createdAt: "desc" },
          { id: "desc" },
        ],
        skip: (page - 1) * limit,
        take: limit,
      }),

      prisma.moderationLog.count(),
    ]);

    const totalPages = Math.ceil(total / limit);

    res.status(200).json({
      success: true,
      data: {
        logs,
        pagination: {
          page,
          limit,
          total,
          totalPages,
          hasNextPage: page < totalPages,
          hasPreviousPage: page > 1,
        },
      },
    });
  } catch (error) {
    console.error("Moderation audit log error:", error);

    res.status(500).json({
      success: false,
      message: "Unable to retrieve moderation logs.",
    });
  }
});

export default router;