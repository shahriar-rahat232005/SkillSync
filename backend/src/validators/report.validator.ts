import { z } from "zod";

export const reportIdSchema = z
  .string()
  .trim()
  .min(1)
  .max(191);

export const reportTargetTypeSchema = z.enum([
  "USER",
  "PROJECT",
]);

export const reportReasonSchema = z.enum([
  "SPAM",
  "HARASSMENT",
  "INAPPROPRIATE_CONTENT",
  "FRAUD",
  "IMPERSONATION",
  "MISLEADING_INFORMATION",
  "OTHER",
]);

export const reportStatusSchema = z.enum([
  "PENDING",
  "UNDER_REVIEW",
  "RESOLVED",
  "DISMISSED",
]);

export const createReportSchema = z
  .object({
    targetType: reportTargetTypeSchema,

    targetId: reportIdSchema,

    reason: reportReasonSchema,

    description: z
      .string()
      .trim()
      .min(3)
      .max(2000)
      .optional(),
  })
  .strict()
  .superRefine((data, context) => {
    if (
      data.reason === "OTHER" &&
      !data.description
    ) {
      context.addIssue({
        code: "custom",
        path: ["description"],
        message:
          "Please provide a description for other report reasons.",
      });
    }
  });

const paginationFields = {
  page: z.coerce
    .number()
    .int()
    .min(1)
    .max(10000)
    .default(1),

  limit: z.coerce
    .number()
    .int()
    .min(1)
    .max(50)
    .default(10),
};

export const myReportsQuerySchema = z
  .object({
    ...paginationFields,

    status: reportStatusSchema.optional(),

    targetType:
      reportTargetTypeSchema.optional(),
  })
  .strict();

export const blockedUsersQuerySchema = z
  .object({
    ...paginationFields,
  })
  .strict();

export const blockUserSchema = z
  .object({
    userId: reportIdSchema,
  })
  .strict();

export const adminReportsQuerySchema = z
  .object({
    ...paginationFields,

    status: reportStatusSchema.optional(),

    targetType:
      reportTargetTypeSchema.optional(),

    reason: reportReasonSchema.optional(),

    search: z
      .string()
      .trim()
      .max(191)
      .optional(),

    sort: z
      .enum(["newest", "oldest"])
      .default("newest"),
  })
  .strict();

export const reviewReportSchema = z
  .object({
    status: z.enum([
      "UNDER_REVIEW",
      "RESOLVED",
      "DISMISSED",
    ]),

    reviewNote: z
      .string()
      .trim()
      .min(3)
      .max(2000)
      .optional(),
  })
  .strict()
  .superRefine((data, context) => {
    if (
      data.status !== "UNDER_REVIEW" &&
      !data.reviewNote
    ) {
      context.addIssue({
        code: "custom",
        path: ["reviewNote"],
        message:
          "A review note is required when resolving or dismissing a report.",
      });
    }
  });