import { z } from "zod";

const ratingScoreSchema = z
  .number()
  .int("Rating must be a whole number")
  .min(1, "Rating must be at least 1")
  .max(5, "Rating cannot exceed 5");

const ratingReviewSchema = z
  .string()
  .trim()
  .max(500, "Review must not exceed 500 characters")
  .nullable()
  .optional();

// Validate a new collaborator rating.
export const createRatingSchema = z
  .object({
    recipientId: z
      .string()
      .trim()
      .min(1, "Recipient ID is required")
      .max(191, "Invalid recipient ID"),

    score: ratingScoreSchema,

    review: ratingReviewSchema,
  })
  .strict();

// Validate an existing rating update.
export const updateRatingSchema = z
  .object({
    score: ratingScoreSchema.optional(),

    review: ratingReviewSchema,
  })
  .strict()
  .refine(
    (data) => Object.keys(data).length > 0,
    "At least one field must be provided for update",
  );

export type CreateRatingInput = z.infer<
  typeof createRatingSchema
>;

export type UpdateRatingInput = z.infer<
  typeof updateRatingSchema
>;