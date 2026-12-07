import { Router } from "express";
import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requireUnblockedConversation,
} from "../middleware/chat-blocking.middleware";

import {
  getBlockingRelationship,
  getBlockedInteractionUserIds,
  isInteractionBlocked,
  lockInteractionUsers,
} from "../services/blocking.service";

import {
  chatIdSchema,
  createConversationSchema,
  sendMessageSchema,
  chatPaginationSchema,
  chatUserSearchSchema,
  markMessagesReadSchema,
} from "../validators/chat.validator";

import {
  emitConversationChanged,
  emitNewMessage,
  emitMessagesRead,
  emitNewNotification,
  emitNotificationChanged,
} from "../sockets/chat.socket";

const router = Router();

const publicUserSelect = {
  id: true,
  fullName: true,
  username: true,
} as const;

const conversationInclude = {
  firstUser: { select: publicUserSelect },
  secondUser: { select: publicUserSelect },
} as const;

const messageInclude = {
  sender: { select: publicUserSelect },
} as const;

// Restrict conversation access to its participants.
async function findConversation(
  conversationId: string,
  userId: string,
) {
  return prisma.conversation.findFirst({
    where: {
      id: conversationId,
      OR: [
        { firstUserId: userId },
        { secondUserId: userId },
      ],
    },
    include: conversationInclude,
  });
}

// ======================================================
// 1. Search for users.
// ======================================================

router.get(
  "/chat/users",
  authenticate,
  requireVerifiedEmail,

  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        chatUserSearchSchema.safeParse(req.query);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid search parameters",
        });

        return;
      }

      const userId = req.userId!;

      const { search, page, limit } =
        validation.data;

      // Exclude users involved in a blocking relationship.
      const blockedUserIds =
        await getBlockedInteractionUserIds(userId);

      const where = {
        id: {
          notIn: [
            userId,
            ...blockedUserIds,
          ],
        },

        isEmailVerified: true,
        isSuspended: false,

        OR: [
          {
            fullName: {
              contains: search,
            },
          },
          {
            username: {
              contains: search,
            },
          },
        ],
      };

      const [users, totalUsers] =
        await prisma.$transaction([
          prisma.user.findMany({
            where,
            select: publicUserSelect,

            orderBy: [
              { fullName: "asc" },
              { id: "asc" },
            ],

            skip: (page - 1) * limit,
            take: limit,
          }),

          prisma.user.count({ where }),
        ]);

      res.status(200).json({
        success: true,
        message: "Users retrieved successfully",

        data: {
          users,

          pagination: {
            currentPage: page,
            pageSize: limit,
            totalUsers,

            totalPages:
              Math.ceil(totalUsers / limit),
          },
        },
      });
    } catch (error) {
      console.error(
        "Chat user search error:",
        error,
      );

      res.status(500).json({
        success: false,
        message: "Unable to search users",
      });
    }
  },
);

// ======================================================
// 2. Create or retrieve a private conversation.
// ======================================================

router.post(
  "/chat/conversations",
  authenticate,
  requireVerifiedEmail,

  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        createConversationSchema.safeParse(
          req.body,
        );

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid recipient ID",
        });

        return;
      }

      const userId = req.userId!;

      const { recipientId } =
        validation.data;

      if (userId === recipientId) {
        res.status(400).json({
          success: false,
          message: "You cannot message yourself",
        });

        return;
      }

      const [firstUserId, secondUserId] = [
        userId,
        recipientId,
      ].sort();

      const uniquePair = {
        firstUserId,
        secondUserId,
      };

      const result =
        await prisma.$transaction(
          async (tx) => {
            // Use the same locks as block/unblock.
            const usersExist =
              await lockInteractionUsers(
                tx,
                userId,
                recipientId,
              );

            if (!usersExist) {
              return {
                status: "UNAVAILABLE",
              } as const;
            }

            const sender =
              await tx.user.findFirst({
                where: {
                  id: userId,
                  isEmailVerified: true,
                  isSuspended: false,
                },

                select: {
                  id: true,
                },
              });

            if (!sender) {
              return {
                status: "SENDER_UNAVAILABLE",
              } as const;
            }

            const recipient =
              await tx.user.findFirst({
                where: {
                  id: recipientId,
                  isEmailVerified: true,
                  isSuspended: false,
                },

                select: publicUserSelect,
              });

            if (!recipient) {
              return {
                status: "UNAVAILABLE",
              } as const;
            }

            const blocked =
              await isInteractionBlocked(
                userId,
                recipientId,
                tx,
              );

            if (blocked) {
              return {
                status: "BLOCKED",
              } as const;
            }

            const conversation =
              await tx.conversation.upsert({
                where: {
                  firstUserId_secondUserId:
                    uniquePair,
                },

                update: {},
                create: uniquePair,

                include: conversationInclude,
              });

            return {
              status: "SUCCESS",
              conversation,
            } as const;
          },
        );

      if (result.status === "UNAVAILABLE") {
        res.status(404).json({
          success: false,
          code: "RECIPIENT_UNAVAILABLE",
          message: "Recipient is unavailable",
        });

        return;
      }

      if (
        result.status === "SENDER_UNAVAILABLE"
      ) {
        res.status(403).json({
          success: false,
          code: "ACCOUNT_UNAVAILABLE",
          message:
            "Your account cannot create conversations",
        });

        return;
      }

      if (result.status === "BLOCKED") {
        res.status(403).json({
          success: false,
          code: "INTERACTION_BLOCKED",
          message:
            "Messaging is unavailable for this user.",
        });

        return;
      }

      emitConversationChanged(
        [userId, recipientId],
        result.conversation.id,
      );

      res.status(200).json({
        success: true,
        message:
          "Conversation retrieved successfully",

        data: {
          conversation: {
            ...result.conversation,
            isBlocked: false,
            blockedByMe: false,
          },
        },
      });
    } catch (error) {
      console.error(
        "Create conversation error:",
        error,
      );

      res.status(500).json({
        success: false,
        message: "Unable to create conversation",
      });
    }
  },
);

// ======================================================
// 3. Retrieve the current user's conversations.
// ======================================================

router.get(
  "/chat/conversations",
  authenticate,
  requireVerifiedEmail,

  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        chatPaginationSchema.safeParse(
          req.query,
        );

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message:
            "Invalid pagination parameters",
        });

        return;
      }

      const userId = req.userId!;

      const { page, limit } =
        validation.data;

      const where = {
        OR: [
          { firstUserId: userId },
          { secondUserId: userId },
        ],
      };

      const [
        conversations,
        totalConversations,
        blocks,
      ] = await prisma.$transaction([
        prisma.conversation.findMany({
          where,

          include: {
            ...conversationInclude,

            messages: {
              take: 1,

              orderBy: [
                { createdAt: "desc" },
                { id: "desc" },
              ],

              include: messageInclude,
            },

            _count: {
              select: {
                messages: {
                  where: {
                    senderId: {
                      not: userId,
                    },

                    readAt: null,
                  },
                },
              },
            },
          },

          orderBy: [
            { lastMessageAt: "desc" },
            { createdAt: "desc" },
            { id: "desc" },
          ],

          skip: (page - 1) * limit,
          take: limit,
        }),

        prisma.conversation.count({
          where,
        }),

        prisma.userBlock.findMany({
          where: {
            OR: [
              { blockerId: userId },
              { blockedUserId: userId },
            ],
          },

          select: {
            blockerId: true,
            blockedUserId: true,
          },
        }),
      ]);

      const blockedByMeIds = new Set(
        blocks
          .filter(
            (block) =>
              block.blockerId === userId,
          )
          .map(
            (block) =>
              block.blockedUserId,
          ),
      );

      const blockedInteractionIds =
        new Set(
          blocks.map((block) =>
            block.blockerId === userId
              ? block.blockedUserId
              : block.blockerId,
          ),
        );

      const results = conversations.map(
        ({
          messages,
          _count,
          ...conversation
        }) => {
          const otherUser =
            conversation.firstUserId === userId
              ? conversation.secondUser
              : conversation.firstUser;

          return {
            ...conversation,

            otherUser,

            lastMessage:
              messages[0] ?? null,

            unreadCount:
              _count.messages,

            isBlocked:
              blockedInteractionIds.has(
                otherUser.id,
              ),

            blockedByMe:
              blockedByMeIds.has(
                otherUser.id,
              ),
          };
        },
      );

      res.status(200).json({
        success: true,
        message:
          "Conversations retrieved successfully",

        data: {
          conversations: results,

          pagination: {
            currentPage: page,
            pageSize: limit,
            totalConversations,

            totalPages: Math.ceil(
              totalConversations / limit,
            ),
          },
        },
      });
    } catch (error) {
      console.error(
        "Get conversations error:",
        error,
      );

      res.status(500).json({
        success: false,
        message:
          "Unable to retrieve conversations",
      });
    }
  },
);

// ======================================================
// 4. Retrieve the total unread message count.
// ======================================================

router.get(
  "/chat/unread-count",
  authenticate,
  requireVerifiedEmail,

  async (req: AuthenticatedRequest, res) => {
    try {
      const userId = req.userId!;

      const unreadCount =
        await prisma.message.count({
          where: {
            senderId: {
              not: userId,
            },

            readAt: null,

            conversation: {
              OR: [
                {
                  firstUserId: userId,
                },
                {
                  secondUserId: userId,
                },
              ],
            },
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
        "Unread message count error:",
        error,
      );

      res.status(500).json({
        success: false,
        message:
          "Unable to retrieve unread message count",
      });
    }
  },
);

// ======================================================
// 5. Retrieve conversation message history.
// ======================================================

router.get(
  "/chat/conversations/:id/messages",
  authenticate,
  requireVerifiedEmail,

  async (req: AuthenticatedRequest, res) => {
    try {
      const id =
        chatIdSchema.safeParse(
          req.params.id,
        );

      const pagination =
        chatPaginationSchema.safeParse(
          req.query,
        );

      if (
        !id.success ||
        !pagination.success
      ) {
        res.status(400).json({
          success: false,
          message:
            "Invalid request parameters",
        });

        return;
      }

      const userId = req.userId!;

      const conversation =
        await findConversation(
          id.data,
          userId,
        );

      if (!conversation) {
        res.status(404).json({
          success: false,
          message: "Conversation not found",
        });

        return;
      }

      const otherUserId =
        conversation.firstUserId === userId
          ? conversation.secondUserId
          : conversation.firstUserId;

      const relationship =
        await getBlockingRelationship(
          userId,
          otherUserId,
        );

      const { page, limit } =
        pagination.data;

      const where = {
        conversationId:
          conversation.id,
      };

      const [messages, totalMessages] =
        await prisma.$transaction([
          prisma.message.findMany({
            where,

            include: messageInclude,

            orderBy: [
              { createdAt: "desc" },
              { id: "desc" },
            ],

            skip: (page - 1) * limit,
            take: limit,
          }),

          prisma.message.count({
            where,
          }),
        ]);

      // Existing history remains accessible
      // even when either user is blocked.
      res.status(200).json({
        success: true,
        message:
          "Messages retrieved successfully",

        data: {
          conversation: {
            ...conversation,

            isBlocked:
              relationship.isBlocked,

            blockedByMe:
              relationship.blockedByMe,
          },

          messages,

          pagination: {
            currentPage: page,
            pageSize: limit,
            totalMessages,

            totalPages:
              Math.ceil(totalMessages / limit),
          },
        },
      });
    } catch (error) {
      console.error(
        "Get messages error:",
        error,
      );

      res.status(500).json({
        success: false,
        message:
          "Unable to retrieve messages",
      });
    }
  },
);

// ======================================================
// 6. Send a private message.
// ======================================================

router.post(
  "/chat/conversations/:id/messages",
  authenticate,
  requireVerifiedEmail,
  requireUnblockedConversation,

  async (req: AuthenticatedRequest, res) => {
    try {
      const id =
        chatIdSchema.safeParse(
          req.params.id,
        );

      const validation =
        sendMessageSchema.safeParse(
          req.body,
        );

      if (
        !id.success ||
        !validation.success
      ) {
        res.status(400).json({
          success: false,

          message: validation.success
            ? "Invalid conversation ID"
            : validation.error.issues[0]
                ?.message ??
              "Invalid message",
        });

        return;
      }

      const userId = req.userId!;

      const conversation =
        await findConversation(
          id.data,
          userId,
        );

      if (!conversation) {
        res.status(404).json({
          success: false,
          message: "Conversation not found",
        });

        return;
      }

      const recipientId =
        conversation.firstUserId === userId
          ? conversation.secondUserId
          : conversation.firstUserId;

      const result =
        await prisma.$transaction(
          async (tx) => {
            // Lock both users before checking
            // the blocking relationship.
            const usersExist =
              await lockInteractionUsers(
                tx,
                userId,
                recipientId,
              );

            if (!usersExist) {
              return {
                status: "UNAVAILABLE",
              } as const;
            }

            const sender =
              await tx.user.findFirst({
                where: {
                  id: userId,
                  isEmailVerified: true,
                  isSuspended: false,
                },

                select: {
                  id: true,
                },
              });

            if (!sender) {
              return {
                status: "SENDER_UNAVAILABLE",
              } as const;
            }

            const recipient =
              await tx.user.findFirst({
                where: {
                  id: recipientId,
                  isEmailVerified: true,
                  isSuspended: false,
                },

                select: {
                  id: true,
                },
              });

            if (!recipient) {
              return {
                status: "UNAVAILABLE",
              } as const;
            }

            // Authoritative blocking check.
            // This prevents a race between
            // blocking and message creation.
            const blocked =
              await isInteractionBlocked(
                userId,
                recipientId,
                tx,
              );

            if (blocked) {
              return {
                status: "BLOCKED",
              } as const;
            }

            // Preserve existing message/read
            // operation serialization.
            const lockedConversation =
              await tx.$queryRaw<
                Array<{ id: string }>
              >`
                SELECT id
                FROM Conversation
                WHERE id = ${conversation.id}
                FOR UPDATE
              `;

            if (
              lockedConversation.length !== 1
            ) {
              return {
                status: "NOT_FOUND",
              } as const;
            }

            const message =
              await tx.message.create({
                data: {
                  conversationId:
                    conversation.id,

                  senderId: userId,

                  content:
                    validation.data.content,
                },

                include: messageInclude,
              });

            await tx.conversation.update({
              where: {
                id: conversation.id,
              },

              data: {
                lastMessageAt:
                  message.createdAt,
              },
            });

            const notification =
              await tx.notification.create({
                data: {
                  type: "NEW_MESSAGE",

                  title: "New message",

                  content:
                    `${message.sender.fullName} sent you a message.`,

                  recipientId,

                  actorId: userId,

                  conversationId:
                    conversation.id,
                },
              });

            return {
              status: "SUCCESS",
              message,
              notification,
            } as const;
          },
        );

      if (result.status === "BLOCKED") {
        res.status(403).json({
          success: false,
          code: "INTERACTION_BLOCKED",
          message:
            "Messaging is unavailable for this conversation.",
        });

        return;
      }

      if (result.status === "UNAVAILABLE") {
        res.status(403).json({
          success: false,
          code: "RECIPIENT_UNAVAILABLE",
          message:
            "Recipient is unavailable",
        });

        return;
      }

      if (
        result.status === "SENDER_UNAVAILABLE"
      ) {
        res.status(403).json({
          success: false,
          code: "ACCOUNT_UNAVAILABLE",
          message:
            "Your account cannot send messages",
        });

        return;
      }

      if (result.status === "NOT_FOUND") {
        res.status(404).json({
          success: false,
          message:
            "Conversation not found",
        });

        return;
      }

      // Emit events only after a successful
      // database transaction.
      emitNewMessage(
        [userId, recipientId],
        conversation.id,
        result.message,
      );

      emitConversationChanged(
        [userId, recipientId],
        conversation.id,
      );

      emitNewNotification(
        recipientId,
        result.notification,
      );

      res.status(201).json({
        success: true,
        message:
          "Message sent successfully",

        data: {
          message: result.message,
        },
      });
    } catch (error) {
      console.error(
        "Send message error:",
        error,
      );

      res.status(500).json({
        success: false,
        message:
          "Unable to send message",
      });
    }
  },
);

// ======================================================
// 7. Mark received messages as read.
// ======================================================

router.patch(
  "/chat/conversations/:id/read",
  authenticate,
  requireVerifiedEmail,

  async (req: AuthenticatedRequest, res) => {
    try {
      const id =
        chatIdSchema.safeParse(
          req.params.id,
        );

      const validation =
        markMessagesReadSchema.safeParse(
          req.body,
        );

      if (
        !id.success ||
        !validation.success
      ) {
        res.status(400).json({
          success: false,
          message:
            "Invalid request parameters",
        });

        return;
      }

      const userId = req.userId!;

      const conversation =
        await findConversation(
          id.data,
          userId,
        );

      if (!conversation) {
        res.status(404).json({
          success: false,
          message:
            "Conversation not found",
        });

        return;
      }

      const otherUserId =
        conversation.firstUserId === userId
          ? conversation.secondUserId
          : conversation.firstUserId;

      const result =
        await prisma.$transaction(
          async (tx) => {
            const usersExist =
              await lockInteractionUsers(
                tx,
                userId,
                otherUserId,
              );

            if (!usersExist) {
              return null;
            }

            const blocked =
              await isInteractionBlocked(
                userId,
                otherUserId,
                tx,
              );

            await tx.$queryRaw`
              SELECT id
              FROM Conversation
              WHERE id = ${conversation.id}
              FOR UPDATE
            `;

            const targetMessage =
              await tx.message.findFirst({
                where: {
                  id:
                    validation.data.messageId,

                  conversationId:
                    conversation.id,
                },

                select: {
                  id: true,
                  createdAt: true,
                },
              });

            if (!targetMessage) {
              return null;
            }

            const readAt = new Date();

            const updated =
              await tx.message.updateMany({
                where: {
                  conversationId:
                    conversation.id,

                  senderId: {
                    not: userId,
                  },

                  readAt: null,

                  OR: [
                    {
                      createdAt: {
                        lt:
                          targetMessage.createdAt,
                      },
                    },
                    {
                      createdAt:
                        targetMessage.createdAt,

                      id: {
                        lte:
                          targetMessage.id,
                      },
                    },
                  ],
                },

                data: {
                  readAt,
                },
              });

            const remainingUnread =
              await tx.message.count({
                where: {
                  conversationId:
                    conversation.id,

                  senderId: {
                    not: userId,
                  },

                  readAt: null,
                },
              });

            if (remainingUnread === 0) {
              await tx.notification.updateMany({
                where: {
                  recipientId: userId,

                  conversationId:
                    conversation.id,

                  type: "NEW_MESSAGE",

                  readAt: null,
                },

                data: {
                  readAt,
                },
              });
            }

            return {
              readAt,

              updatedCount:
                updated.count,

              remainingUnread,

              blocked,
            };
          },
        );

      if (!result) {
        res.status(404).json({
          success: false,
          message:
            "Message not found",
        });

        return;
      }

      // Allow users to clear their own unread
      // messages while blocking is active.
      // Do not broadcast new read-receipt
      // events to the other participant.
      const participants =
        result.blocked
          ? [userId]
          : [
              conversation.firstUserId,
              conversation.secondUserId,
            ];

      emitMessagesRead(
        participants,
        conversation.id,
        userId,
        validation.data.messageId,
        result.readAt,
      );

      emitConversationChanged(
        participants,
        conversation.id,
      );

      emitNotificationChanged(userId);

      res.status(200).json({
        success: true,
        message:
          "Messages marked as read",

        data: {
          readAt: result.readAt,

          updatedCount:
            result.updatedCount,

          remainingUnread:
            result.remainingUnread,
        },
      });
    } catch (error) {
      console.error(
        "Mark messages read error:",
        error,
      );

      res.status(500).json({
        success: false,
        message:
          "Unable to mark messages as read",
      });
    }
  },
);

export default router;