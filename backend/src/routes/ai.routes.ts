import { Router } from "express";

import {
  authenticate,
  requireVerifiedEmail,
} from "../middleware/auth.middleware";

import {
  createRateLimiter,
} from "../middleware/rate-limit.middleware";

import {
  generateAiSchema,
} from "../validators/ai.validator";

import {
  AiServiceError,
  generateAiContent,
} from "../services/generative-ai.service";

import recommendationRoutes from "./recommendation.routes";

const router = Router();

// ============================================================
// AI rate limiting
// ============================================================

const aiIpRateLimiter = createRateLimiter({
  windowMs: 60 * 1000,
  maxRequests: 15,
  keyType: "ip",
  message:
    "Too many AI requests. Please try again later.",
});

const aiUserRateLimiter = createRateLimiter({
  windowMs: 60 * 1000,
  maxRequests: 5,
  keyType: "user",
  message:
    "You can make up to five AI requests per minute.",
});

const aiDailyRateLimiter = createRateLimiter({
  windowMs: 24 * 60 * 60 * 1000,
  maxRequests: 30,
  keyType: "user",
  message:
    "Your daily AI request limit has been reached.",
});

// ============================================================
// POST /api/ai/generate
// ============================================================

router.post(
  "/generate",

  aiIpRateLimiter,

  authenticate,

  requireVerifiedEmail,

  aiUserRateLimiter,

  aiDailyRateLimiter,

  async (req, res) => {
    res.setHeader("Cache-Control", "no-store");

    const validation = generateAiSchema.safeParse(
      req.body,
    );

    if (!validation.success) {
      res.status(400).json({
        success: false,

        message:
          validation.error.issues[0]?.message ||
          "Invalid AI request.",

        code: "AI_VALIDATION_ERROR",

        errors: validation.error.issues.map(
          (issue) => ({
            field: issue.path.join("."),
            message: issue.message,
          }),
        ),
      });

      return;
    }

    try {
      const result = await generateAiContent(
        validation.data,
      );

      res.status(200).json({
        success: true,

        message:
          "AI content generated successfully.",

        data: result,
      });
    } catch (error) {
      if (error instanceof AiServiceError) {
        if (error.retryAfterSeconds) {
          res.setHeader(
            "Retry-After",
            error.retryAfterSeconds,
          );
        }

        res.status(error.statusCode).json({
          success: false,

          message: error.message,

          code: error.code,

          ...(error.retryAfterSeconds
            ? {
                retryAfterSeconds:
                  error.retryAfterSeconds,
              }
            : {}),
        });

        return;
      }

      console.error(
        "Unexpected AI route error:",
        error instanceof Error
          ? error.name
          : "Unknown error",
      );

      res.status(500).json({
        success: false,

        message:
          "Unable to generate AI content. Please try again.",

        code: "AI_INTERNAL_ERROR",
      });
    }
  },
);

// ============================================================
// Personalized recommendation routes.
//
// GET /api/ai/skills
// PUT /api/ai/skills
// GET /api/ai/recommendations
// ============================================================

router.use("/", recommendationRoutes);

export default router;