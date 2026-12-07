import { Router } from "express";
import { z } from "zod";

import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  createRateLimiter,
} from "../middleware/rate-limit.middleware";

const router = Router();

const recommendationRateLimiter = createRateLimiter({
  windowMs: 60 * 1000,
  maxRequests: 30,
  keyType: "user",
  message: "Too many requests. Please try again later.",
});

const updateSkillsSchema = z.object({
  skills: z.array(
    z.string().trim().min(1).max(100),
  ).max(30),
});

// All recommendation endpoints require authentication.
router.use(
  authenticate,
  requireVerifiedEmail,
  recommendationRateLimiter,
);

router.use((_req, res, next) => {
  res.setHeader("Cache-Control", "no-store");
  next();
});

// ============================================================
// GET /api/ai/skills
// Retrieve the current user's personal skills.
// ============================================================

router.get(
  "/skills",
  async (req: AuthenticatedRequest, res) => {
    try {
      const userId = req.userId!;

      const userSkills = await prisma.userSkill.findMany({
        where: { userId },
        select: {
          skillName: true,
        },
        orderBy: {
          skillName: "asc",
        },
      });

      res.status(200).json({
        success: true,
        data: {
          skills: userSkills.map(
            (skill) => skill.skillName,
          ),
        },
      });
    } catch (error) {
      console.error("Get personal skills error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to retrieve your skills.",
        code: "SKILLS_FETCH_ERROR",
      });
    }
  },
);

// ============================================================
// PUT /api/ai/skills
// Replace the current user's personal skills.
// ============================================================

router.put(
  "/skills",
  async (req: AuthenticatedRequest, res) => {
    const validation = updateSkillsSchema.safeParse(
      req.body,
    );

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message:
          validation.error.issues[0]?.message ||
          "Invalid skills information.",
        code: "SKILLS_VALIDATION_ERROR",
      });

      return;
    }

    const userId = req.userId!;

    // Remove duplicate skills regardless of letter case.
    const uniqueSkills = new Map<string, string>();

    for (const skill of validation.data.skills) {
      const normalized = skill.trim().toLowerCase();

      if (!uniqueSkills.has(normalized)) {
        uniqueSkills.set(normalized, skill.trim());
      }
    }

    const skills = Array.from(uniqueSkills.values());

    try {
      const savedSkills = await prisma.$transaction(
        async (tx) => {
          // Serialize concurrent updates for this user.
          await tx.$queryRaw`
            SELECT id
            FROM User
            WHERE id = ${userId}
            FOR UPDATE
          `;

          await tx.userSkill.deleteMany({
            where: { userId },
          });

          if (skills.length > 0) {
            await tx.userSkill.createMany({
              data: skills.map((skillName) => ({
                userId,
                skillName,
              })),
              skipDuplicates: true,
            });
          }

          return tx.userSkill.findMany({
            where: { userId },
            select: {
              skillName: true,
            },
            orderBy: {
              skillName: "asc",
            },
          });
        },
      );

      res.status(200).json({
        success: true,
        message: "Personal skills updated successfully.",
        data: {
          skills: savedSkills.map(
            (skill) => skill.skillName,
          ),
        },
      });
    } catch (error) {
      console.error("Update personal skills error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to update your skills.",
        code: "SKILLS_UPDATE_ERROR",
      });
    }
  },
);

// ============================================================
// GET /api/ai/recommendations
// Retrieve personalized recommendation input data.
// ============================================================

router.get(
  "/recommendations",
  async (req: AuthenticatedRequest, res) => {
    try {
      const userId = req.userId!;
      const now = new Date();

      const [
        userSkills,
        bookmarkedProjects,
        likedProjects,
        collaborations,
        candidateProjects,
      ] = await prisma.$transaction([
        // Personal skills.
        prisma.userSkill.findMany({
          where: { userId },
          select: {
            skillName: true,
          },
          orderBy: {
            skillName: "asc",
          },
        }),

        // Bookmarked visible project categories.
        prisma.bookmark.findMany({
          where: {
            userId,
            project: {
              isHidden: false,
            },
          },
          select: {
            project: {
              select: {
                id: true,
                category: true,
              },
            },
          },
        }),

        // Liked visible project categories.
        prisma.like.findMany({
          where: {
            userId,
            project: {
              isHidden: false,
            },
          },
          select: {
            project: {
              select: {
                id: true,
                category: true,
              },
            },
          },
        }),

        // Accepted visible collaboration categories.
        prisma.joinRequest.findMany({
          where: {
            userId,
            status: "ACCEPTED",
            project: {
              isHidden: false,
            },
          },
          select: {
            project: {
              select: {
                id: true,
                category: true,
              },
            },
          },
        }),

        // Eligible visible project candidates.
        prisma.project.findMany({
          where: {
            status: "OPEN",
            isHidden: false,

            ownerId: {
              not: userId,
            },

            teamSize: {
              gt: 1,
            },

            OR: [
              {
                deadline: null,
              },
              {
                deadline: {
                  gt: now,
                },
              },
            ],

            // Exclude projects already requested by this user.
            joinRequests: {
              none: {
                userId,
              },
            },
          },

          select: {
            id: true,
            title: true,
            description: true,
            category: true,
            status: true,
            location: true,
            latitude: true,
            longitude: true,
            youtubeVideoId: true,
            coverImageUrl: true,
            teamSize: true,
            deadline: true,
            ownerId: true,
            createdAt: true,
            updatedAt: true,

            owner: {
              select: {
                id: true,
                fullName: true,
                username: true,
                profileImageUrl: true,
              },
            },

            requiredSkills: {
              select: {
                id: true,
                skillName: true,
              },
            },

            _count: {
              select: {
                joinRequests: {
                  where: {
                    status: "ACCEPTED",
                  },
                },
              },
            },
          },

          orderBy: [
            {
              createdAt: "desc",
            },
            {
              id: "desc",
            },
          ],

          take: 200,
        }),
      ]);

      // ======================================================
      // Calculate category preferences from user activity.
      // ======================================================

      const categoryScores: Record<string, number> = {};

      function addCategoryScores(
        records: Array<{
          project: {
            id: string;
            category: string;
          };
        }>,
        weight: number,
      ) {
        const seenProjects = new Set<string>();

        for (const record of records) {
          const { id, category } = record.project;

          if (seenProjects.has(id)) {
            continue;
          }

          seenProjects.add(id);

          categoryScores[category] =
            (categoryScores[category] ?? 0) + weight;
        }
      }

      addCategoryScores(bookmarkedProjects, 2);
      addCategoryScores(likedProjects, 1);
      addCategoryScores(collaborations, 3);

      const categoryPreferences: Record<string, number> =
        {};

      const maximumScore = Math.max(
        0,
        ...Object.values(categoryScores),
      );

      if (maximumScore > 0) {
        for (const [category, score] of Object.entries(
          categoryScores,
        )) {
          categoryPreferences[category] =
            score / maximumScore;
        }
      }

      // ======================================================
      // Exclude projects with no available team positions.
      // ======================================================

      const acceptedCollaboratorCounts:
        Record<string, number> = {};

      const projects = candidateProjects
        .filter((project) => {
          const acceptedCount =
            project._count.joinRequests;

          return acceptedCount < project.teamSize - 1;
        })
        .map(({ _count, ...project }) => {
          acceptedCollaboratorCounts[project.id] =
            _count.joinRequests;

          return project;
        });

      res.status(200).json({
        success: true,
        data: {
          currentUserId: userId,

          userSkills: userSkills.map(
            (skill) => skill.skillName,
          ),

          categoryPreferences,

          acceptedCollaboratorCounts,

          projects,

          candidateCount: projects.length,
        },
      });
    } catch (error) {
      console.error(
        "Recommendation data error:",
        error,
      );

      res.status(500).json({
        success: false,
        message:
          "Unable to retrieve project recommendations.",
        code: "RECOMMENDATION_FETCH_ERROR",
      });
    }
  },
);

export default router;