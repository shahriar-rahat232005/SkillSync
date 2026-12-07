import { Router } from "express";

import type {
  Prisma,
} from "../generated/prisma/client";

import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  createRateLimiter,
} from "../middleware/rate-limit.middleware";

import {
  blockUserSchema,
  blockedUsersQuerySchema,
  reportIdSchema,
} from "../validators/report.validator";

import {
  getBlockingRelationship,
  lockInteractionUsers,
} from "../services/blocking.service";

import {
  emitConversationChanged,
} from "../sockets/chat.socket";

const router = Router();

const blockSelect = {
  id: true,
  blockedUserId: true,
  createdAt: true,

  blockedUser: {
    select: {
      id: true,
      fullName: true,
      username: true,
      profileImageUrl: true,
    },
  },
} satisfies Prisma.UserBlockSelect;

const blockMutationLimiter =
  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 20,
    keyType: "user",
  });

const blockReadLimiter =
  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 60,
    keyType: "user",
  });

function noStore(
  _req: unknown,
  res: import("express").Response,
  next: import("express").NextFunction,
): void {
  res.setHeader(
    "Cache-Control",
    "no-store",
  );

  next();
}

// Notify connected participants that their
// conversation state may need to be refreshed.
async function refreshConversation(
  firstUserId: string,
  secondUserId: string,
): Promise<void> {
  try {
    const [first, second] = [
      firstUserId,
      secondUserId,
    ].sort();

    const conversation =
      await prisma.conversation.findUnique({
        where: {
          firstUserId_secondUserId: {
            firstUserId: first,
            secondUserId: second,
          },
        },

        select: {
          id: true,
        },
      });

    if (conversation) {
      emitConversationChanged(
        [firstUserId, secondUserId],
        conversation.id,
      );
    }
  } catch (error) {
    console.error(
      "Blocking conversation refresh error:",
      error,
    );
  }
}

// ======================================================
// POST /api/blocks
// Block another user.
// ======================================================

router.post(
  "/blocks",
  noStore,
  authenticate,
  requireVerifiedEmail,
  blockMutationLimiter,

  async (req: AuthenticatedRequest, res) => {
    const validation =
      blockUserSchema.safeParse(req.body);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "BLOCK_VALIDATION_ERROR",
        message: "Invalid user ID.",
        errors: validation.error.issues,
      });

      return;
    }

    const blockerId = req.userId!;
    const blockedUserId =
      validation.data.userId;

    if (blockerId === blockedUserId) {
      res.status(400).json({
        success: false,
        code: "SELF_BLOCK_FORBIDDEN",
        message:
          "You cannot block yourself.",
      });

      return;
    }

    try {
      const result =
        await prisma.$transaction(
          async (tx) => {
            const usersExist =
              await lockInteractionUsers(
                tx,
                blockerId,
                blockedUserId,
              );

            if (!usersExist) {
              return {
                status: "NOT_FOUND",
              } as const;
            }

            const existing =
              await tx.userBlock.findUnique({
                where: {
                  blockerId_blockedUserId: {
                    blockerId,
                    blockedUserId,
                  },
                },

                select: blockSelect,
              });

            if (existing) {
              return {
                status: "EXISTING",
                block: existing,
              } as const;
            }

            const block =
              await tx.userBlock.create({
                data: {
                  blockerId,
                  blockedUserId,
                },

                select: blockSelect,
              });

            return {
              status: "CREATED",
              block,
            } as const;
          },
        );

      if (result.status === "NOT_FOUND") {
        res.status(404).json({
          success: false,
          code: "USER_NOT_FOUND",
          message: "User not found.",
        });

        return;
      }

      if (result.status === "CREATED") {
        await refreshConversation(
          blockerId,
          blockedUserId,
        );
      }

      res
        .status(
          result.status === "CREATED"
            ? 201
            : 200,
        )
        .json({
          success: true,

          message:
            result.status === "CREATED"
              ? "User blocked successfully."
              : "User is already blocked.",

          data: {
            block: result.block,
            blockedByMe: true,
          },
        });
    } catch (error) {
      console.error(
        "Block user error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "USER_BLOCK_ERROR",
        message: "Unable to block user.",
      });
    }
  },
);

// ======================================================
// DELETE /api/blocks/:userId
// Remove a block created by the current user.
// ======================================================

router.delete(
  "/blocks/:userId",
  noStore,
  authenticate,
  requireVerifiedEmail,
  blockMutationLimiter,

  async (req: AuthenticatedRequest, res) => {
    const validation =
      reportIdSchema.safeParse(
        req.params.userId,
      );

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "INVALID_USER_ID",
        message: "Invalid user ID.",
      });

      return;
    }

    const blockerId = req.userId!;
    const blockedUserId = validation.data;

    if (blockerId === blockedUserId) {
      res.status(400).json({
        success: false,
        code: "SELF_BLOCK_FORBIDDEN",
        message: "Invalid block target.",
      });

      return;
    }

    try {
      const result =
        await prisma.$transaction(
          async (tx) => {
            const usersExist =
              await lockInteractionUsers(
                tx,
                blockerId,
                blockedUserId,
              );

            if (!usersExist) {
              return {
                removed: false,
                isBlocked: false,
              };
            }

            const deleted =
              await tx.userBlock.deleteMany({
                where: {
                  blockerId,
                  blockedUserId,
                },
              });

            const relationship =
              await getBlockingRelationship(
                blockerId,
                blockedUserId,
                tx,
              );

            return {
              removed: deleted.count > 0,
              isBlocked:
                relationship.isBlocked,
            };
          },
        );

      if (result.removed) {
        await refreshConversation(
          blockerId,
          blockedUserId,
        );
      }

      res.status(200).json({
        success: true,

        message: result.removed
          ? "User unblocked successfully."
          : "No active block was found.",

        data: {
          userId: blockedUserId,
          blockedByMe: false,
          isBlocked: result.isBlocked,
        },
      });
    } catch (error) {
      console.error(
        "Unblock user error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "USER_UNBLOCK_ERROR",
        message: "Unable to unblock user.",
      });
    }
  },
);

// ======================================================
// GET /api/blocks/me
// Retrieve users blocked by the current user.
// ======================================================

router.get(
  "/blocks/me",
  noStore,
  authenticate,
  requireVerifiedEmail,
  blockReadLimiter,

  async (req: AuthenticatedRequest, res) => {
    const validation =
      blockedUsersQuerySchema.safeParse(
        req.query,
      );

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "BLOCK_VALIDATION_ERROR",
        message:
          "Invalid pagination parameters.",
      });

      return;
    }

    const { page, limit } =
      validation.data;

    const where = {
      blockerId: req.userId!,
    };

    try {
      const [blocks, total] =
        await prisma.$transaction([
          prisma.userBlock.findMany({
            where,

            select: blockSelect,

            orderBy: [
              { createdAt: "desc" },
              { id: "desc" },
            ],

            skip: (page - 1) * limit,
            take: limit,
          }),

          prisma.userBlock.count({
            where,
          }),
        ]);

      const totalPages =
        Math.ceil(total / limit);

      res.status(200).json({
        success: true,
        data: {
          blocks,

          pagination: {
            page,
            limit,
            total,
            totalPages,
            hasNextPage:
              page < totalPages,
            hasPreviousPage:
              page > 1,
          },
        },
      });
    } catch (error) {
      console.error(
        "Get blocked users error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "BLOCK_RETRIEVAL_ERROR",
        message:
          "Unable to retrieve blocked users.",
      });
    }
  },
);

// ======================================================
// GET /api/blocks/:userId/status
// Retrieve the current interaction restriction.
// ======================================================

router.get(
  "/blocks/:userId/status",
  noStore,
  authenticate,
  requireVerifiedEmail,
  blockReadLimiter,

  async (req: AuthenticatedRequest, res) => {
    const validation =
      reportIdSchema.safeParse(
        req.params.userId,
      );

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "INVALID_USER_ID",
        message: "Invalid user ID.",
      });

      return;
    }

    const userId = req.userId!;
    const targetId = validation.data;

    try {
      const target =
        await prisma.user.findUnique({
          where: {
            id: targetId,
          },

          select: {
            id: true,
          },
        });

      if (!target) {
        res.status(404).json({
          success: false,
          code: "USER_NOT_FOUND",
          message: "User not found.",
        });

        return;
      }

      const relationship =
        await getBlockingRelationship(
          userId,
          targetId,
        );

      res.status(200).json({
        success: true,
        data: {
          userId: targetId,
          blockedByMe:
            relationship.blockedByMe,
          isBlocked:
            relationship.isBlocked,
        },
      });
    } catch (error) {
      console.error(
        "Get block status error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "BLOCK_STATUS_ERROR",
        message:
          "Unable to retrieve blocking status.",
      });
    }
  },
);

export default router;