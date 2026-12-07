import { Router } from "express";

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
  requireAdmin,
} from "../middleware/admin.middleware";

import {
  createRateLimiter,
} from "../middleware/rate-limit.middleware";

import {
  adminReportsQuerySchema,
  reportIdSchema,
  reviewReportSchema,
} from "../validators/report.validator";

const router = Router();

const userSummarySelect = {
  id: true,
  fullName: true,
  username: true,
  profileImageUrl: true,
} satisfies Prisma.UserSelect;

const adminReportSelect = {
  id: true,
  targetType: true,
  targetId: true,
  targetLabel: true,
  reason: true,
  description: true,
  status: true,

  reporterId: true,

  reporter: {
    select: userSummarySelect,
  },

  reportedUserId: true,

  reportedUser: {
    select: {
      ...userSummarySelect,
      role: true,
      isSuspended: true,
    },
  },

  reportedProjectId: true,

  reportedProject: {
    select: {
      id: true,
      title: true,
      category: true,
      status: true,
      isHidden: true,

      owner: {
        select: userSummarySelect,
      },
    },
  },

  reviewedById: true,

  reviewedBy: {
    select: userSummarySelect,
  },

  reviewNote: true,
  reviewedAt: true,
  resolvedAt: true,
  createdAt: true,
  updatedAt: true,
} satisfies Prisma.ReportSelect;

// Administrative authorization and rate limiting.
router.use((_req, res, next) => {
  res.setHeader(
    "Cache-Control",
    "no-store",
  );

  next();
});

router.use(
  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 120,
    keyType: "ip",
  }),
);

router.use(
  authenticate,
  requireVerifiedEmail,
  requireAdmin,
);

router.use(
  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 60,
    keyType: "user",
  }),
);

// ======================================================
// GET /api/admin/reports
// Paginated administrative report listing.
// ======================================================

router.get(
  "/reports",

  async (req: AuthenticatedRequest, res) => {
    const validation =
      adminReportsQuerySchema.safeParse(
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
      reason,
      search,
      sort,
    } = validation.data;

    const where: Prisma.ReportWhereInput = {};

    if (status) {
      where.status = status;
    }

    if (targetType) {
      where.targetType = targetType;
    }

    if (reason) {
      where.reason = reason;
    }

    if (search) {
      where.OR = [
        {
          id: {
            contains: search,
          },
        },
        {
          targetId: {
            contains: search,
          },
        },
        {
          targetLabel: {
            contains: search,
          },
        },
        {
          description: {
            contains: search,
          },
        },
        {
          reporter: {
            is: {
              username: {
                contains: search,
              },
            },
          },
        },
        {
          reporter: {
            is: {
              fullName: {
                contains: search,
              },
            },
          },
        },
      ];
    }

    const direction =
      sort === "oldest"
        ? "asc"
        : "desc";

    try {
      const [reports, total] =
        await prisma.$transaction([
          prisma.report.findMany({
            where,

            select: adminReportSelect,

            orderBy: [
              {
                createdAt: direction,
              },
              {
                id: direction,
              },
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
        "Admin report listing error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "ADMIN_REPORT_RETRIEVAL_ERROR",
        message:
          "Unable to retrieve reports.",
      });
    }
  },
);

// ======================================================
// GET /api/admin/reports/summary
// Administrative report statistics.
// ======================================================

router.get(
  "/reports/summary",

  async (_req, res) => {
    try {
      const [
        totalReports,
        statusGroups,
        targetGroups,
        reasonGroups,
        totalBlocks,
      ] = await prisma.$transaction([
        prisma.report.count(),

        prisma.report.groupBy({
          by: ["status"],

          _count: {
            _all: true,
          },
        }),

        prisma.report.groupBy({
          by: ["targetType"],

          _count: {
            _all: true,
          },
        }),

        prisma.report.groupBy({
          by: ["reason"],

          _count: {
            _all: true,
          },
        }),

        prisma.userBlock.count(),
      ]);

      const statusDistribution = {
        PENDING: 0,
        UNDER_REVIEW: 0,
        RESOLVED: 0,
        DISMISSED: 0,
      };

      for (const group of statusGroups) {
        statusDistribution[group.status] =
          group._count._all;
      }

      const targetDistribution = {
        USER: 0,
        PROJECT: 0,
      };

      for (const group of targetGroups) {
        targetDistribution[group.targetType] =
          group._count._all;
      }

      const reasonDistribution = {
        SPAM: 0,
        HARASSMENT: 0,
        INAPPROPRIATE_CONTENT: 0,
        FRAUD: 0,
        IMPERSONATION: 0,
        MISLEADING_INFORMATION: 0,
        OTHER: 0,
      };

      for (const group of reasonGroups) {
        reasonDistribution[group.reason] =
          group._count._all;
      }

      res.status(200).json({
        success: true,

        data: {
          totalReports,

          pendingReports:
            statusDistribution.PENDING,

          underReviewReports:
            statusDistribution.UNDER_REVIEW,

          resolvedReports:
            statusDistribution.RESOLVED,

          dismissedReports:
            statusDistribution.DISMISSED,

          activeReports:
            statusDistribution.PENDING +
            statusDistribution.UNDER_REVIEW,

          totalBlocks,

          statusDistribution,
          targetDistribution,
          reasonDistribution,
        },
      });
    } catch (error) {
      console.error(
        "Admin report summary error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "ADMIN_REPORT_SUMMARY_ERROR",
        message:
          "Unable to retrieve report statistics.",
      });
    }
  },
);

// ======================================================
// GET /api/admin/reports/:id
// Retrieve a complete report for administrative review.
// ======================================================

router.get(
  "/reports/:id",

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
        await prisma.report.findUnique({
          where: {
            id: validation.data,
          },

          select: adminReportSelect,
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
        "Admin report details error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "ADMIN_REPORT_RETRIEVAL_ERROR",
        message:
          "Unable to retrieve report details.",
      });
    }
  },
);

// ======================================================
// PATCH /api/admin/reports/:id/status
// Review, resolve or dismiss a report.
// ======================================================

router.patch(
  "/reports/:id/status",

  async (req: AuthenticatedRequest, res) => {
    const idValidation =
      reportIdSchema.safeParse(
        req.params.id,
      );

    if (!idValidation.success) {
      res.status(400).json({
        success: false,
        code: "INVALID_REPORT_ID",
        message: "Invalid report ID.",
      });

      return;
    }

    const validation =
      reviewReportSchema.safeParse(
        req.body,
      );

    if (!validation.success) {
      res.status(400).json({
        success: false,
        code: "REPORT_VALIDATION_ERROR",
        message:
          "Invalid report review information.",
        errors: validation.error.issues,
      });

      return;
    }

    const reportId =
      idValidation.data;

    const adminId = req.userId!;

    const {
      status,
      reviewNote,
    } = validation.data;

    try {
      const result =
        await prisma.$transaction(
          async (tx) => {
            const existing =
              await tx.report.findUnique({
                where: {
                  id: reportId,
                },

                select: {
                  id: true,
                  status: true,
                  reporterId: true,
                  reviewedAt: true,
                  reviewedById: true,
                  reviewNote: true,
                  updatedAt: true,
                },
              });

            if (!existing) {
              return {
                status: "NOT_FOUND",
              } as const;
            }

            // Prevent administrators from reviewing
            // reports they submitted themselves.
            if (
              existing.reporterId === adminId
            ) {
              return {
                status: "SELF_REVIEW",
              } as const;
            }

            // Finalized reports cannot be reopened.
            if (
              existing.status === "RESOLVED" ||
              existing.status === "DISMISSED"
            ) {
              return {
                status: "FINALIZED",
              } as const;
            }

            if (existing.status === status) {
              return {
                status: "UNCHANGED",
              } as const;
            }

            const isFinal =
              status === "RESOLVED" ||
              status === "DISMISSED";

            const now = new Date();

            // Compare-and-set update prevents conflicting
            // concurrent administrative review actions.
            const updated =
              await tx.report.updateMany({
                where: {
                  id: reportId,
                  status: existing.status,
                  updatedAt: existing.updatedAt,
                },

                data: {
                  status,

                  reviewedById: adminId,

                  reviewedAt:
                    existing.reviewedAt ?? now,

                  reviewNote:
                    reviewNote ??
                    existing.reviewNote,

                  resolvedAt:
                    isFinal ? now : null,

                  ...(isFinal
                    ? {
                        activeKey: null,
                      }
                    : {}),
                },
              });

            if (updated.count !== 1) {
              return {
                status: "CONFLICT",
              } as const;
            }

            // Record final administrative decisions
            // in the existing moderation audit log.
            if (isFinal) {
              await tx.moderationLog.create({
                data: {
                  adminId,

                  targetId: reportId,

                  action:
                    status === "RESOLVED"
                      ? "RESOLVE_REPORT"
                      : "DISMISS_REPORT",

                  reason: reviewNote!,
                },
              });
            }

            const report =
              await tx.report.findUniqueOrThrow({
                where: {
                  id: reportId,
                },

                select: adminReportSelect,
              });

            return {
              status: "UPDATED",
              report,
            } as const;
          },
        );

      if (result.status === "NOT_FOUND") {
        res.status(404).json({
          success: false,
          code: "REPORT_NOT_FOUND",
          message: "Report not found.",
        });

        return;
      }

      if (result.status === "SELF_REVIEW") {
        res.status(403).json({
          success: false,
          code: "SELF_REVIEW_FORBIDDEN",
          message:
            "You cannot review a report you submitted.",
        });

        return;
      }

      if (result.status === "FINALIZED") {
        res.status(409).json({
          success: false,
          code: "REPORT_ALREADY_FINALIZED",
          message:
            "This report has already been resolved or dismissed.",
        });

        return;
      }

      if (result.status === "UNCHANGED") {
        res.status(409).json({
          success: false,
          code: "REPORT_STATUS_UNCHANGED",
          message:
            "The report already has this status.",
        });

        return;
      }

      if (result.status === "CONFLICT") {
        res.status(409).json({
          success: false,
          code: "REPORT_REVIEW_CONFLICT",
          message:
            "The report was modified by another administrator. Refresh and try again.",
        });

        return;
      }

      res.status(200).json({
        success: true,

        message:
          status === "RESOLVED"
            ? "Report resolved successfully."
            : status === "DISMISSED"
              ? "Report dismissed successfully."
              : "Report marked as under review.",

        data: {
          report: result.report,
        },
      });
    } catch (error) {
      console.error(
        "Admin report review error:",
        error,
      );

      res.status(500).json({
        success: false,
        code: "ADMIN_REPORT_REVIEW_ERROR",
        message:
          "Unable to update report status.",
      });
    }
  },
);

export default router;