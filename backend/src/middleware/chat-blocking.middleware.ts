import type {
  Response,
  NextFunction,
} from "express";

import { prisma } from "../lib/prisma";

import type {
  AuthenticatedRequest,
} from "./auth.middleware";

import {
  isInteractionBlocked,
} from "../services/blocking.service";

export async function requireUnblockedConversation(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const userId = req.userId;

  if (!userId) {
    res.status(401).json({
      success: false,
      code: "AUTHENTICATION_REQUIRED",
      message: "Authentication is required.",
    });

    return;
  }

  const conversationId =
    req.params.id ??
    req.params.conversationId;

  if (
    typeof conversationId !== "string" ||
    !conversationId.trim() ||
    conversationId.length > 191
  ) {
    res.status(400).json({
      success: false,
      code: "INVALID_CONVERSATION_ID",
      message: "Invalid conversation ID.",
    });

    return;
  }

  try {
    const conversation =
      await prisma.conversation.findFirst({
        where: {
          id: conversationId,

          OR: [
            { firstUserId: userId },
            { secondUserId: userId },
          ],
        },

        select: {
          firstUserId: true,
          secondUserId: true,
        },
      });

    if (!conversation) {
      res.status(404).json({
        success: false,
        code: "CONVERSATION_NOT_FOUND",
        message: "Conversation not found.",
      });

      return;
    }

    const blocked =
      await isInteractionBlocked(
        conversation.firstUserId,
        conversation.secondUserId,
      );

    if (blocked) {
      res.status(403).json({
        success: false,
        code: "INTERACTION_BLOCKED",
        message:
          "Messaging is unavailable for this conversation.",
      });

      return;
    }

    next();
  } catch (error) {
    console.error(
      "Conversation blocking check error:",
      error,
    );

    res.status(500).json({
      success: false,
      code: "BLOCKING_CHECK_ERROR",
      message:
        "Unable to verify conversation permissions.",
    });
  }
}