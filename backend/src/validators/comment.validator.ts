import { z } from "zod";

// Validate a new comment.
export const createCommentSchema = z.object({
  content: z
    .string()
    .trim()
    .min(1, "Comment cannot be empty")
    .max(1000, "Comment must not exceed 1000 characters"),
});

// Validate an edited comment.
export const updateCommentSchema = createCommentSchema;

// Validate comment pagination.
export const commentPaginationSchema = z.object({
  page: z.coerce
    .number()
    .int()
    .min(1)
    .default(1),

  limit: z.coerce
    .number()
    .int()
    .min(1)
    .max(50)
    .default(10),
});

export type CreateCommentInput = z.infer<
  typeof createCommentSchema
>;

export type UpdateCommentInput = z.infer<
  typeof updateCommentSchema
>;

export type CommentPaginationInput = z.infer<
  typeof commentPaginationSchema
>;