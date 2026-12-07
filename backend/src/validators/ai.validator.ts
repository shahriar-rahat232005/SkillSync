
import { z } from "zod";

export const aiActionSchema = z.enum([
  "PROJECT_IDEAS",
  "IMPROVE_DESCRIPTION",
  "SUGGEST_SKILLS",
  "SUGGEST_ROLES",
  "PROJECT_ROADMAP",
]);

export const aiCategorySchema = z.enum([
  "RESEARCH",
  "PROGRAMMING",
  "ACADEMIC",
  "STARTUP",
  "CREATIVE",
  "TECHNICAL",
  "OTHER",
]);

export const generateAiSchema = z
  .object({
    action: aiActionSchema,

    title: z
      .string()
      .trim()
      .max(191)
      .optional(),

    description: z
      .string()
      .trim()
      .max(3000)
      .optional(),

    category: aiCategorySchema.optional(),

    skills: z
      .array(
        z.string().trim().min(1).max(100),
      )
      .max(20)
      .optional(),

    teamSize: z
      .number()
      .int()
      .min(1)
      .max(100)
      .optional(),

    context: z
      .string()
      .trim()
      .max(1000)
      .optional(),
  })
  .strict()
  .superRefine((data, ctx) => {
    const hasTitle = Boolean(data.title);
    const hasDescription = Boolean(data.description);
    const hasContext = Boolean(data.context);

    if (data.action === "IMPROVE_DESCRIPTION") {
      if (!hasDescription) {
        ctx.addIssue({
          code: "custom",
          path: ["description"],
          message:
            "A project description is required.",
        });
      }

      return;
    }

    if (data.action === "PROJECT_IDEAS") {
      if (
        !hasTitle &&
        !hasDescription &&
        !hasContext &&
        !data.category &&
        !data.skills?.length
      ) {
        ctx.addIssue({
          code: "custom",
          path: ["context"],
          message:
            "Provide a category, skills or project interests.",
        });
      }

      return;
    }

    if (!hasTitle && !hasDescription) {
      ctx.addIssue({
        code: "custom",
        path: ["title"],
        message:
          "Provide a project title or description.",
      });
    }
  });

export type AiAction = z.infer<
  typeof aiActionSchema
>;

export type GenerateAiInput = z.infer<
  typeof generateAiSchema
>;
