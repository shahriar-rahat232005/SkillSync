import { z } from "zod";

export const notificationIdSchema = z
  .string()
  .trim()
  .min(1, "Notification ID is required")
  .max(191, "Invalid notification ID");

// Validate notification pagination and filtering.
export const notificationPaginationSchema = z.object({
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

  unreadOnly: z
    .enum(["true", "false"])
    .default("false")
    .transform((value) => value === "true"),
});