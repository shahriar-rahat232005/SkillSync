import { Router } from "express";
import { createHash } from "node:crypto";

import type {
  Prisma,
} from "../generated/prisma/client";

import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  createRateLimiter,
} from "../middleware/rate-limit.middleware";

import {
  createReportSchema,
  reportIdSchema,
  myReportsQuerySchema,
} from "../validators/report.validator";

const router = Router();

const publicReportSelect = {
  id: true,
  targetType: true,
  targetId: true,
  targetLabel: true,
  reason: true,
  description: true,
  status: true,
  createdAt: true,
  updatedAt: true,
  reviewedAt: true,
  resolvedAt: true,
} satisfies Prisma.ReportSelect;

const reportCreationLimiter =
  createRateLimiter({
    windowMs: 60 * 60 * 1000,
    maxRequests: 10,
    keyType: "user",
    message:
      "Too many report submissions. Please try again later.",
  });

const reportReadLimiter =
  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 60,
    keyType: "user",
  });

function noStore(
  _req: unknown,
  res: import("express").Response,
  next: import("express").NextFunction,
): void {
  res.setHeader(
    "Cache-Control",
    "no-store",
  );

  next();
}

// Generate a deterministic key for active reports.
// The database unique constraint prevents duplicate
// reports even when requests arrive simultaneously.
function createActiveReportKey(
  reporterId: string,
  targetType: string,
  targetId: string,
): string {
  return createHash("sha256")
    .update(
      JSON.stringify([
        reporterId,
        targetType,
        targetId,
      ]),
    )
    .digest("hex");
}

// ======================================================
// POST /api/reports
// Submit a report against a user or project.
// ======================================================

router.post(
  "/reports",
  noStore,
  authenticate,
  requireVerifiedEmail,
  reportCreationLimiter,

  async (req: AuthenticatedRequest, res) => {
    const validation =
      createReportSchema.safeParse(req.body);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "REPORT_VALIDATION_ERROR",
        message: "Invalid report information.",
        errors: validation.error.issues,
      });

      return;
    }

    const reporterId = req.userId!;

    const {
      targetType,
      targetId,
      reason,
      description,
    } = validation.data;

    if (
      targetType === "USER" &&
      targetId === reporterId
    ) {
      res.status(400).json({
        success: false,
        code: "SELF_REPORT_FORBIDDEN",
        message:
          "You cannot report your own account.",
      });

      return;
    }

    try {
      const result =
        await prisma.$transaction(
          async (tx) => {
            let targetLabel: string;

            let reportedUserId:
              | string
              | null = null;

            let reportedProjectId:
              | string
              | null = null;

            if (targetType === "USER") {
              const target =
                await tx.user.findUnique({
                  where: {
                    id: targetId,
                  },

                  select: {
                    id: true,
                    username: true,
                  },
                });

              if (!target) {
                return {
                  status: "NOT_FOUND",
                } as const;
              }

              targetLabel = target.username;
              reportedUserId = target.id;
            } else {
              const target =
                await tx.project.findUnique({
                  where: {
                    id: targetId,
                  },

                  select: {
                    id: true,
                    title: true,
                    ownerId: true,
                  },
                });

              if (!target) {
                return {
                  status: "NOT_FOUND",
                } as const;
              }

              if (
                target.ownerId === reporterId
              ) {
                return {
                  status: "SELF_REPORT",
                } as const;
              }

              targetLabel = target.title;
              reportedProjectId = target.id;
            }

            const activeKey =
              createActiveReportKey(
                reporterId,
                targetType,
                targetId,
              );

            const existing =
              await tx.report.findUnique({
                where: {
                  activeKey,
                },

                select: {
                  id: true,
                },
              });

            if (existing) {
              return {
                status: "DUPLICATE",
              } as const;
            }

            const report =
              await tx.report.create({
                data: {
                  reporterId,
                  targetType,
                  targetId,
                  targetLabel,
                  reportedUserId,
                  reportedProjectId,
                  reason,
                  description:
                    description ?? null,
                  status: "PENDING",
                  activeKey,
                },

                select: publicReportSelect,
              });

            return {
              status: "CREATED",
              report,
            } as const;
          },
        );

      if (result.status === "NOT_FOUND") {
        res.status(404).json({
          success: false,
          code: "REPORT_TARGET_NOT_FOUND",
          message:
            "The reported user or project was not found.",
        });

        return;
      }

      if (result.status === "SELF_REPORT") {
        res.status(400).json({
          success: false,
          code: "SELF_REPORT_FORBIDDEN",
          message:
            "You cannot report your own project.",
        });

        return;
      }

      if (result.status === "DUPLICATE") {
        res.status(409).json({
          success: false,
          code: "ACTIVE_REPORT_EXISTS",
          message:
            "You already have an active report against this target.",
        });

        return;
      }

      res.status(201).json({
        success: true,
        message:
          "Report submitted successfully.",
        data: {
          report: result.report,
        },
      });
    } catch (error) {
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error
      ) {
        if (error.code === "P2002") {
          res.status(409).json({
            success: false,
            code: "ACTIVE_REPORT_EXISTS",
            message:
              "You already have an active report against this target.",
          });

          return;
        }

        if (error.code === "P2003") {
          res.status(409).json({
            success: false,
            code: "REPORT_TARGET_CHANGED",
            message:
              "The reported target is no longer available.",
          });

          return;
        }
      }

      console.error(
        "Create report error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "REPORT_CREATION_ERROR",
        message: "Unable to submit report.",
      });
    }
  },
);

// ======================================================
// GET /api/reports/me
// Retrieve the authenticated user's submitted reports.
// ======================================================

router.get(
  "/reports/me",
  noStore,
  authenticate,
  requireVerifiedEmail,
  reportReadLimiter,

  async (req: AuthenticatedRequest, res) => {
    const validation =
      myReportsQuerySchema.safeParse(
        req.query,
      );

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "REPORT_VALIDATION_ERROR",
        message:
          "Invalid report query parameters.",
        errors: validation.error.issues,
      });

      return;
    }

    const {
      page,
      limit,
      status,
      targetType,
    } = validation.data;

    const where: Prisma.ReportWhereInput = {
      reporterId: req.userId!,
    };

    if (status) {
      where.status = status;
    }

    if (targetType) {
      where.targetType = targetType;
    }

    try {
      const [reports, total] =
        await prisma.$transaction([
          prisma.report.findMany({
            where,

            select: publicReportSelect,

            orderBy: [
              { createdAt: "desc" },
              { id: "desc" },
            ],

            skip: (page - 1) * limit,
            take: limit,
          }),

          prisma.report.count({
            where,
          }),
        ]);

      const totalPages =
        Math.ceil(total / limit);

      res.status(200).json({
        success: true,
        data: {
          reports,

          pagination: {
            page,
            limit,
            total,
            totalPages,
            hasNextPage:
              page < totalPages,
            hasPreviousPage:
              page > 1,
          },
        },
      });
    } catch (error) {
      console.error(
        "Get submitted reports error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "REPORT_RETRIEVAL_ERROR",
        message:
          "Unable to retrieve reports.",
      });
    }
  },
);

// ======================================================
// GET /api/reports/:id
// Retrieve one report owned by the current user.
// ======================================================

router.get(
  "/reports/:id",
  noStore,
  authenticate,
  requireVerifiedEmail,
  reportReadLimiter,

  async (req: AuthenticatedRequest, res) => {
    const validation =
      reportIdSchema.safeParse(
        req.params.id,
      );

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "INVALID_REPORT_ID",
        message: "Invalid report ID.",
      });

      return;
    }

    try {
      const report =
        await prisma.report.findFirst({
          where: {
            id: validation.data,
            reporterId: req.userId!,
          },

          select: publicReportSelect,
        });

      if (!report) {
        res.status(404).json({
          success: false,
          code: "REPORT_NOT_FOUND",
          message: "Report not found.",
        });

        return;
      }

      res.status(200).json({
        success: true,
        data: {
          report,
        },
      });
    } catch (error) {
      console.error(
        "Get report details error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "REPORT_RETRIEVAL_ERROR",
        message:
          "Unable to retrieve report details.",
      });
    }
  },
);

export default router;