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

// OpenStreetMap coordinate validation.
export const latitudeSchema = z
  .number()
  .finite()
  .min(-90, "Latitude must be at least -90")
  .max(90, "Latitude must not exceed 90")
  .nullable()
  .optional();

export const longitudeSchema = z
  .number()
  .finite()
  .min(-180, "Longitude must be at least -180")
  .max(180, "Longitude must not exceed 180")
  .nullable()
  .optional();

// Store only the YouTube video ID.
export const youtubeVideoIdSchema = z
  .string()
  .trim()
  .regex(
    /^[A-Za-z0-9_-]{11}$/,
    "Invalid YouTube video ID",
  )
  .nullable()
  .optional();

// Coordinates must be supplied or removed together.
function validateCoordinatePair(
  data: {
    latitude?: number | null;
    longitude?: number | null;
  },
  ctx: z.RefinementCtx,
) {
  const { latitude, longitude } = data;

  if (latitude === undefined && longitude === undefined) {
    return;
  }

  if (latitude === null && longitude === null) {
    return;
  }

  if (
    typeof latitude === "number" &&
    typeof longitude === "number"
  ) {
    return;
  }

  ctx.addIssue({
    code: "custom",
    path: ["latitude"],
    message:
      "Latitude and longitude must be provided or removed together",
  });
}

// Shared project fields for creation and editing.
const projectFieldsSchema = z.object({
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

  latitude: latitudeSchema,

  longitude: longitudeSchema,

  youtubeVideoId: youtubeVideoIdSchema,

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

// Validate project creation.
export const createProjectSchema = projectFieldsSchema
  .superRefine(validateCoordinatePair);

export type CreateProjectInput = z.infer<
  typeof createProjectSchema
>;

// Validate partial project updates.
export const updateProjectSchema = projectFieldsSchema
  .partial()
  .refine(
    (data) => Object.keys(data).length > 0,
    "At least one field must be provided for update",
  )
  .superRefine(validateCoordinatePair);

export type UpdateProjectInput = z.infer<
  typeof updateProjectSchema
>;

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