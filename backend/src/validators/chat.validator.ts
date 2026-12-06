import { z } from "zod";

// Validate database identifiers.
export const chatIdSchema = z
  .string()
  .trim()
  .min(1, "ID is required")
  .max(191, "Invalid ID");

// Create or retrieve a private conversation.
export const createConversationSchema = z.object({
  recipientId: chatIdSchema,
});

// Validate outgoing text messages.
export const sendMessageSchema = z.object({
  content: z
    .string()
    .trim()
    .min(1, "Message cannot be empty")
    .max(5000, "Message cannot exceed 5000 characters"),
});

// Validate conversation and message pagination.
export const chatPaginationSchema = z.object({
  page: z.coerce
    .number()
    .int()
    .min(1)
    .max(1_000_000)
    .default(1),

  limit: z.coerce
    .number()
    .int()
    .min(1)
    .max(50)
    .default(20),
});

// Search for users to start a conversation.
export const chatUserSearchSchema = z.object({
  search: z
    .string()
    .trim()
    .min(1, "Search text is required")
    .max(100),

  page: z.coerce
    .number()
    .int()
    .min(1)
    .max(1_000_000)
    .default(1),

  limit: z.coerce
    .number()
    .int()
    .min(1)
    .max(50)
    .default(20),
});

// Mark received messages as read up to a known message.
export const markMessagesReadSchema = z.object({
  messageId: chatIdSchema,
});