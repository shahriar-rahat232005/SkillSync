import { z } from "zod";

export const projectCategorySchema = z.enum([
  "RESEARCH",
  "PROGRAMMING",
  "ACADEMIC",
  "STARTUP",
  "CREATIVE",
  "TECHNICAL",
  "OTHER",
]);

export const projectStatusSchema = z.enum([
  "OPEN",
  "IN_PROGRESS",
  "COMPLETED",
  "CANCELLED",
]);

export const createProjectSchema = z.object({
  title: z
    .string()
    .trim()
    .min(3, "Project title must be at least 3 characters")
    .max(191, "Project title must not exceed 191 characters"),

  description: z
    .string()
    .trim()
    .min(20, "Description must be at least 20 characters"),

  category: projectCategorySchema,

  skills: z
    .array(
      z.string()
        .trim()
        .min(1, "Skill name cannot be empty")
        .max(100, "Skill name must not exceed 100 characters"),
    )
    .min(1, "At least one required skill must be provided")
    .max(20, "You can add up to 20 required skills")
    .refine(
      (skills) =>
        new Set(skills.map((skill) => skill.toLowerCase())).size ===
        skills.length,
      "Duplicate skills are not allowed",
    ),

  location: z
    .string()
    .trim()
    .max(191, "Location must not exceed 191 characters")
    .optional()
    .nullable(),

  teamSize: z
    .number()
    .int("Team size must be a whole number")
    .min(2, "Team size must be at least 2")
    .max(50, "Team size cannot exceed 50"),

  deadline: z
    .string()
    .datetime()
    .optional()
    .nullable(),
});

export type CreateProjectInput = z.infer<typeof createProjectSchema>;

export const updateProjectSchema = createProjectSchema
  .partial()
  .refine(
    (data) => Object.keys(data).length > 0,
    "At least one field must be provided for update",
  );

export type UpdateProjectInput = z.infer<typeof updateProjectSchema>;

// Validate a project status update.
export const updateProjectStatusSchema = z
  .object({
    status: projectStatusSchema,
  })
  .strict();

export type UpdateProjectStatusInput = z.infer<
  typeof updateProjectStatusSchema
>;

// Validate a new join request.
export const createJoinRequestSchema = z.object({
  message: z
    .string()
    .trim()
    .max(1000, "Message must not exceed 1000 characters")
    .optional()
    .nullable(),
});

// Validate the project owner's decision.
export const updateJoinRequestSchema = z.object({
  status: z.enum(["ACCEPTED", "REJECTED"]),
});

export type CreateJoinRequestInput = z.infer<
  typeof createJoinRequestSchema
>;

export type UpdateJoinRequestInput = z.infer<
  typeof updateJoinRequestSchema
>;