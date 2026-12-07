import { z } from "zod";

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

  search: z.string()
    .trim()
    .max(191)
    .optional(),

  sort: z.enum([
    "newest",
    "oldest",
  ]).default("newest"),
};

export const adminUsersQuerySchema = z.object({
  ...paginationFields,

  role: z.enum([
    "USER",
    "ADMIN",
  ]).optional(),

  verification: z.enum([
    "verified",
    "unverified",
  ]).optional(),
}).strict();

export const adminProjectsQuerySchema = z.object({
  ...paginationFields,

  category: z.enum([
    "RESEARCH",
    "PROGRAMMING",
    "ACADEMIC",
    "STARTUP",
    "CREATIVE",
    "TECHNICAL",
    "OTHER",
  ]).optional(),

  status: z.enum([
    "OPEN",
    "IN_PROGRESS",
    "COMPLETED",
    "CANCELLED",
  ]).optional(),
}).strict();

export const adminAnalyticsQuerySchema = z.object({
  days: z.coerce
    .number()
    .int()
    .min(7)
    .max(90)
    .default(30),
}).strict();

export const adminIdSchema = z.string()
  .trim()
  .min(1)
  .max(191);