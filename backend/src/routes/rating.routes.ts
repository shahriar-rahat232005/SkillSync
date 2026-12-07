import { Router } from "express";
import { prisma } from "../lib/prisma";
import { ProjectStatus } from "../generated/prisma/enums";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requireVisibleProject,
} from "../middleware/project-moderation.middleware";

import {
  createRatingSchema,
  updateRatingSchema,
} from "../validators/rating.validator";

import {
  checkRatingEligibility,
} from "../utils/rating-eligibility";

import {
  createActivityNotification,
  publishActivityNotification,
} from "../services/notification.service";

import { emitRatingChanged } from "../sockets/chat.socket";

const router = Router();

const publicUserSelect = {
  id: true,
  fullName: true,
  username: true,
} as const;

const ratingInclude = {
  reviewer: {
    select: publicUserSelect,
  },
  recipient: {
    select: publicUserSelect,
  },
  project: {
    select: {
      id: true,
      title: true,
    },
  },
} as const;

function hasErrorCode(
  error: unknown,
  code: string,
): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    "code" in error &&
    error.code === code
  );
}

// 1. Get eligible collaborators for rating.
router.get(
  "/projects/:id/rating-candidates",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const userId = req.userId!;

      const project = await prisma.project.findUnique({
        where: {
          id: projectId,
          isHidden: false,
        },
        select: {
          id: true,
          title: true,
          status: true,
          owner: {
            select: publicUserSelect,
          },
          joinRequests: {
            where: {
              status: "ACCEPTED",
            },
            select: {
              user: {
                select: publicUserSelect,
              },
            },
          },
        },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const collaborators = [
        project.owner,
        ...project.joinRequests.map(
          (request) => request.user,
        ),
      ];

      if (
        !collaborators.some(
          (user) => user.id === userId,
        )
      ) {
        res.status(403).json({
          success: false,
          message: "You are not a collaborator on this project",
        });
        return;
      }

      if (project.status !== ProjectStatus.COMPLETED) {
        res.status(400).json({
          success: false,
          message: "Ratings are only allowed for completed projects",
        });
        return;
      }

      const existingRatings = await prisma.rating.findMany({
        where: {
          projectId,
          reviewerId: userId,
          project: {
            isHidden: false,
          },
        },
        select: {
          id: true,
          recipientId: true,
          score: true,
          review: true,
          createdAt: true,
          updatedAt: true,
        },
      });

      const ratingsByRecipient = new Map(
        existingRatings.map((rating) => [
          rating.recipientId,
          rating,
        ]),
      );

      const candidates = collaborators
        .filter((user) => user.id !== userId)
        .map((user) => ({
          ...user,
          isOwner: user.id === project.owner.id,
          existingRating:
            ratingsByRecipient.get(user.id) ?? null,
        }));

      res.status(200).json({
        success: true,
        message: "Rating candidates retrieved successfully",
        data: {
          project: {
            id: project.id,
            title: project.title,
            status: project.status,
          },
          candidates,
        },
      });
    } catch (error) {
      console.error("Get rating candidates error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to retrieve rating candidates",
      });
    }
  },
);

// 2. Submit a collaborator rating.
router.post(
  "/projects/:id/ratings",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation = createRatingSchema.safeParse(
        req.body,
      );

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid rating information",
          errors: validation.error.flatten().fieldErrors,
        });
        return;
      }

      const projectId = req.params.id as string;
      const reviewerId = req.userId!;

      const {
        recipientId,
        score,
        review,
      } = validation.data;

      const eligibility = await checkRatingEligibility(
        projectId,
        reviewerId,
        recipientId,
      );

      if (!eligibility.eligible) {
        res.status(eligibility.statusCode).json({
          success: false,
          message: eligibility.message,
        });
        return;
      }

      const result = await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`
          SELECT id
          FROM Project
          WHERE id = ${projectId}
          FOR UPDATE
        `;

        const project = await tx.project.findUnique({
          where: {
            id: projectId,
            isHidden: false,
          },
          select: {
            id: true,
          },
        });

        if (!project) {
          return null;
        }

        const rating = await tx.rating.create({
          data: {
            projectId,
            reviewerId,
            recipientId,
            score,
            review: review || null,
          },
          include: ratingInclude,
        });

        const notification =
          await createActivityNotification(tx, {
            type: "NEW_RATING",
            title: "New collaborator rating",
            content:
              `${rating.reviewer.fullName} rated you for ${rating.project.title}.`,
            recipientId,
            actorId: reviewerId,
            projectId,
          });

        return {
          rating,
          notification,
        };
      });

      if (!result) {
        res.status(404).json({
          success: false,
          code: "PROJECT_NOT_FOUND",
          message: "Project not found",
        });
        return;
      }

      publishActivityNotification(result.notification);

      emitRatingChanged(
        [reviewerId, recipientId],
        projectId,
        recipientId,
      );

      res.status(201).json({
        success: true,
        message: "Rating submitted successfully",
        data: {
          rating: result.rating,
        },
      });
    } catch (error) {
      if (hasErrorCode(error, "P2002")) {
        res.status(409).json({
          success: false,
          message: "You have already rated this collaborator for this project",
        });
        return;
      }

      if (hasErrorCode(error, "P2003")) {
        res.status(409).json({
          success: false,
          message: "The project or collaborator is no longer available",
        });
        return;
      }

      console.error("Create rating error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to submit rating",
      });
    }
  },
);

// 3. Update a submitted rating.
router.patch(
  "/ratings/:id",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation = updateRatingSchema.safeParse(
        req.body,
      );

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid rating information",
          errors: validation.error.flatten().fieldErrors,
        });
        return;
      }

      const ratingId = req.params.id as string;

      const existingRating = await prisma.rating.findUnique({
        where: {
          id: ratingId,
          project: {
            isHidden: false,
          },
        },
        select: {
          id: true,
          reviewerId: true,
          recipientId: true,
          projectId: true,
        },
      });

      if (!existingRating) {
        res.status(404).json({
          success: false,
          message: "Rating not found",
        });
        return;
      }

      if (existingRating.reviewerId !== req.userId) {
        res.status(403).json({
          success: false,
          message: "You can only edit your own ratings",
        });
        return;
      }

      const eligibility = await checkRatingEligibility(
        existingRating.projectId,
        existingRating.reviewerId,
        existingRating.recipientId,
      );

      if (!eligibility.eligible) {
        res.status(eligibility.statusCode).json({
          success: false,
          message: eligibility.message,
        });
        return;
      }

      const { score, review } = validation.data;

      const rating = await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`
          SELECT id
          FROM Project
          WHERE id = ${existingRating.projectId}
          FOR UPDATE
        `;

        const project = await tx.project.findUnique({
          where: {
            id: existingRating.projectId,
            isHidden: false,
          },
          select: {
            id: true,
          },
        });

        if (!project) {
          return null;
        }

        return tx.rating.update({
          where: {
            id: ratingId,
            reviewerId: req.userId!,
            project: {
              isHidden: false,
            },
          },
          data: {
            ...(score !== undefined
              ? { score }
              : {}),
            ...(review !== undefined
              ? { review: review || null }
              : {}),
          },
          include: ratingInclude,
        });
      });

      if (!rating) {
        res.status(404).json({
          success: false,
          message: "Rating not found",
        });
        return;
      }

      emitRatingChanged(
        [rating.reviewerId, rating.recipientId],
        rating.projectId,
        rating.recipientId,
      );

      res.status(200).json({
        success: true,
        message: "Rating updated successfully",
        data: { rating },
      });
    } catch (error) {
      if (hasErrorCode(error, "P2025")) {
        res.status(404).json({
          success: false,
          message: "Rating no longer exists",
        });
        return;
      }

      console.error("Update rating error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to update rating",
      });
    }
  },
);

// 4. Delete a submitted rating.
router.delete(
  "/ratings/:id",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const ratingId = req.params.id as string;

      const rating = await prisma.rating.findUnique({
        where: {
          id: ratingId,
          project: {
            isHidden: false,
          },
        },
        select: {
          id: true,
          reviewerId: true,
          recipientId: true,
          projectId: true,
        },
      });

      if (!rating) {
        res.status(404).json({
          success: false,
          message: "Rating not found",
        });
        return;
      }

      if (rating.reviewerId !== req.userId) {
        res.status(403).json({
          success: false,
          message: "You can only delete your own ratings",
        });
        return;
      }

      const result = await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`
          SELECT id
          FROM Project
          WHERE id = ${rating.projectId}
          FOR UPDATE
        `;

        return tx.rating.deleteMany({
          where: {
            id: ratingId,
            reviewerId: req.userId!,
            project: {
              isHidden: false,
            },
          },
        });
      });

      if (result.count === 0) {
        res.status(404).json({
          success: false,
          message: "Rating no longer exists",
        });
        return;
      }

      emitRatingChanged(
        [rating.reviewerId, rating.recipientId],
        rating.projectId,
        rating.recipientId,
      );

      res.status(200).json({
        success: true,
        message: "Rating deleted successfully",
      });
    } catch (error) {
      console.error("Delete rating error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to delete rating",
      });
    }
  },
);

// 5. Get received ratings and rating summary.
// Ratings associated with hidden projects are excluded.
router.get(
  "/users/:id/ratings",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const recipientId = req.params.id as string;

      const pageValue = Number(req.query.page ?? 1);
      const limitValue = Number(req.query.limit ?? 10);

      if (
        !Number.isSafeInteger(pageValue) ||
        pageValue < 1 ||
        pageValue > 1000000 ||
        !Number.isSafeInteger(limitValue) ||
        limitValue < 1 ||
        limitValue > 50
      ) {
        res.status(400).json({
          success: false,
          message: "Invalid pagination parameters",
        });
        return;
      }

      const page = pageValue;
      const limit = limitValue;

      const result = await prisma.$transaction(
        async (tx) => {
          const user = await tx.user.findUnique({
            where: {
              id: recipientId,
            },
            select: publicUserSelect,
          });

          if (!user) {
            return null;
          }

          const where = {
            recipientId,
            project: {
              isHidden: false,
            },
          };

          const summary = await tx.rating.aggregate({
            where,
            _avg: {
              score: true,
            },
            _count: {
              _all: true,
            },
          });

          const ratings = await tx.rating.findMany({
            where,
            include: ratingInclude,
            orderBy: [
              { createdAt: "desc" },
              { id: "desc" },
            ],
            skip: (page - 1) * limit,
            take: limit,
          });

          return {
            user,
            ratings,
            summary: {
              averageRating:
                summary._avg.score === null
                  ? null
                  : Number(
                      summary._avg.score.toFixed(2),
                    ),
              totalRatings: summary._count._all,
            },
            pagination: {
              currentPage: page,
              pageSize: limit,
              totalRatings: summary._count._all,
              totalPages: Math.ceil(
                summary._count._all / limit,
              ),
            },
          };
        },
        {
          isolationLevel: "RepeatableRead",
        },
      );

      if (!result) {
        res.status(404).json({
          success: false,
          message: "User not found",
        });
        return;
      }

      res.status(200).json({
        success: true,
        message: "User ratings retrieved successfully",
        data: result,
      });
    } catch (error) {
      console.error("Get user ratings error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to retrieve user ratings",
      });
    }
  },
);

export default router;