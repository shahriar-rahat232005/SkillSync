import { Router } from "express";

import type {
  Response,
} from "express";

import { Prisma } from "../generated/prisma/client";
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
  adminUsersQuerySchema,
  adminProjectsQuerySchema,
  adminAnalyticsQuerySchema,
  adminIdSchema,
} from "../validators/admin.validator";

const router = Router();

const DAY_MS = 24 * 60 * 60 * 1000;

// Prevent caching of administrative information.
router.use((_req, res, next) => {
  res.setHeader("Cache-Control", "no-store");
  next();
});

// Apply security middleware to every admin endpoint.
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

// Explicitly select safe user fields.
// Never return password hashes or verification codes.
const userSelect = {
  id: true,
  fullName: true,
  username: true,
  email: true,
  role: true,
  isEmailVerified: true,
  isPhoneVerified: true,
  profileImageUrl: true,
  createdAt: true,
  updatedAt: true,

  _count: {
    select: {
      ownedProjects: true,
      joinRequests: true,
      comments: true,
      ratingsReceived: true,
    },
  },
} satisfies Prisma.UserSelect;

const projectSelect = {
  id: true,
  title: true,
  description: true,
  category: true,
  status: true,
  location: true,
  teamSize: true,
  deadline: true,
  coverImageUrl: true,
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
      joinRequests: true,
      likes: true,
      comments: true,
      ratings: true,
      attachments: true,
    },
  },
} satisfies Prisma.ProjectSelect;

function pagination(
  page: number,
  limit: number,
  total: number,
) {
  const totalPages = Math.ceil(total / limit);

  return {
    page,
    limit,
    total,
    totalPages,
    hasNextPage: page < totalPages,
    hasPreviousPage: page > 1,
  };
}

function serverError(
  res: Response,
  error: unknown,
  operation: string,
): void {
  console.error(
    `Admin ${operation} error:`,
    error,
  );

  res.status(500).json({
    success: false,
    message: `Unable to ${operation}`,
    code: "ADMIN_OPERATION_ERROR",
  });
}

// GET /api/admin/me
router.get(
  "/me",
  async (req: AuthenticatedRequest, res) => {
    try {
      const user = await prisma.user.findUnique({
        where: {
          id: req.userId!,
        },
        select: {
          id: true,
          fullName: true,
          username: true,
          email: true,
          role: true,
          isEmailVerified: true,
          profileImageUrl: true,
          createdAt: true,
        },
      });

      if (!user) {
        res.status(404).json({
          success: false,
          message: "Administrator not found",
        });

        return;
      }

      res.json({
        success: true,
        data: {
          user,
        },
      });
    } catch (error) {
      serverError(
        res,
        error,
        "retrieve administrator",
      );
    }
  },
);

// GET /api/admin/dashboard
router.get("/dashboard", async (_req, res) => {
  try {
    const since = new Date(
      Date.now() - 30 * DAY_MS,
    );

    const [
      totalUsers,
      verifiedUsers,
      totalAdmins,
      newUsers,
      totalProjects,
      openProjects,
      inProgressProjects,
      completedProjects,
      cancelledProjects,
      newProjects,
      totalJoinRequests,
      pendingJoinRequests,
      acceptedJoinRequests,
      totalLikes,
      totalComments,
      totalRatings,
      totalMessages,
      averageRating,
      categories,
      recentUsers,
      recentProjects,
    ] = await prisma.$transaction([
      prisma.user.count(),

      prisma.user.count({
        where: {
          isEmailVerified: true,
        },
      }),

      prisma.user.count({
        where: {
          role: "ADMIN",
        },
      }),

      prisma.user.count({
        where: {
          createdAt: {
            gte: since,
          },
        },
      }),

      prisma.project.count(),

      prisma.project.count({
        where: {
          status: "OPEN",
        },
      }),

      prisma.project.count({
        where: {
          status: "IN_PROGRESS",
        },
      }),

      prisma.project.count({
        where: {
          status: "COMPLETED",
        },
      }),

      prisma.project.count({
        where: {
          status: "CANCELLED",
        },
      }),

      prisma.project.count({
        where: {
          createdAt: {
            gte: since,
          },
        },
      }),

      prisma.joinRequest.count(),

      prisma.joinRequest.count({
        where: {
          status: "PENDING",
        },
      }),

      prisma.joinRequest.count({
        where: {
          status: "ACCEPTED",
        },
      }),

      prisma.like.count(),
      prisma.comment.count(),
      prisma.rating.count(),
      prisma.message.count(),

      prisma.rating.aggregate({
        _avg: {
          score: true,
        },
      }),

      prisma.project.groupBy({
        by: ["category"],
        _count: {
          _all: true,
        },
      }),

      prisma.user.findMany({
        take: 5,
        orderBy: [
          { createdAt: "desc" },
          { id: "desc" },
        ],
        select: userSelect,
      }),

      prisma.project.findMany({
        take: 5,
        orderBy: [
          { createdAt: "desc" },
          { id: "desc" },
        ],
        select: projectSelect,
      }),
    ]);

    res.json({
      success: true,

      data: {
        statistics: {
          totalUsers,
          verifiedUsers,
          unverifiedUsers:
            totalUsers - verifiedUsers,

          totalAdmins,
          newUsersLast30Days: newUsers,

          totalProjects,
          openProjects,
          inProgressProjects,
          completedProjects,
          cancelledProjects,

          activeProjects:
            openProjects + inProgressProjects,

          newProjectsLast30Days: newProjects,

          totalJoinRequests,
          pendingJoinRequests,
          acceptedJoinRequests,

          totalLikes,
          totalComments,
          totalRatings,
          totalMessages,

          averageRating:
            averageRating._avg.score === null
              ? null
              : Number(
                  averageRating._avg.score.toFixed(2),
                ),
        },

        projectCategories: categories.map(
          (item) => ({
            category: item.category,
            count: item._count._all,
          }),
        ),

        recentUsers,
        recentProjects,

        generatedAt: new Date().toISOString(),
      },
    });
  } catch (error) {
    serverError(
      res,
      error,
      "retrieve dashboard statistics",
    );
  }
});

// GET /api/admin/users
router.get("/users", async (req, res) => {
  try {
    const validation =
      adminUsersQuerySchema.safeParse(req.query);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid user query parameters",
        code: "VALIDATION_ERROR",
        errors: validation.error.issues,
      });

      return;
    }

    const {
      page,
      limit,
      search,
      role,
      verification,
      sort,
    } = validation.data;

    const where: Prisma.UserWhereInput = {};

    if (search) {
      where.OR = [
        {
          fullName: {
            contains: search,
          },
        },
        {
          username: {
            contains: search,
          },
        },
        {
          email: {
            contains: search,
          },
        },
      ];
    }

    if (role) {
      where.role = role;
    }

    if (verification) {
      where.isEmailVerified =
        verification === "verified";
    }

    const direction =
      sort === "oldest" ? "asc" : "desc";

    const [users, total] =
      await prisma.$transaction([
        prisma.user.findMany({
          where,
          skip: (page - 1) * limit,
          take: limit,

          orderBy: [
            { createdAt: direction },
            { id: direction },
          ],

          select: userSelect,
        }),

        prisma.user.count({
          where,
        }),
      ]);

    res.json({
      success: true,
      data: {
        users,
        pagination: pagination(
          page,
          limit,
          total,
        ),
      },
    });
  } catch (error) {
    serverError(
      res,
      error,
      "retrieve users",
    );
  }
});

// GET /api/admin/users/:id
router.get("/users/:id", async (req, res) => {
  try {
    const validation =
      adminIdSchema.safeParse(req.params.id);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid user ID",
      });

      return;
    }

    const user = await prisma.user.findUnique({
      where: {
        id: validation.data,
      },

      select: {
        ...userSelect,

        userSkills: {
          select: {
            id: true,
            skillName: true,
          },
          orderBy: {
            skillName: "asc",
          },
        },
      },
    });

    if (!user) {
      res.status(404).json({
        success: false,
        message: "User not found",
        code: "USER_NOT_FOUND",
      });

      return;
    }

    res.json({
      success: true,
      data: {
        user,
      },
    });
  } catch (error) {
    serverError(
      res,
      error,
      "retrieve user details",
    );
  }
});

// GET /api/admin/projects
router.get("/projects", async (req, res) => {
  try {
    const validation =
      adminProjectsQuerySchema.safeParse(req.query);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid project query parameters",
        code: "VALIDATION_ERROR",
        errors: validation.error.issues,
      });

      return;
    }

    const {
      page,
      limit,
      search,
      category,
      status,
      sort,
    } = validation.data;

    const where: Prisma.ProjectWhereInput = {};

    if (search) {
      where.OR = [
        {
          title: {
            contains: search,
          },
        },
        {
          description: {
            contains: search,
          },
        },
        {
          owner: {
            is: {
              username: {
                contains: search,
              },
            },
          },
        },
      ];
    }

    if (category) {
      where.category = category;
    }

    if (status) {
      where.status = status;
    }

    const direction =
      sort === "oldest" ? "asc" : "desc";

    const [projects, total] =
      await prisma.$transaction([
        prisma.project.findMany({
          where,
          skip: (page - 1) * limit,
          take: limit,

          orderBy: [
            { createdAt: direction },
            { id: direction },
          ],

          select: projectSelect,
        }),

        prisma.project.count({
          where,
        }),
      ]);

    res.json({
      success: true,
      data: {
        projects,
        pagination: pagination(
          page,
          limit,
          total,
        ),
      },
    });
  } catch (error) {
    serverError(
      res,
      error,
      "retrieve projects",
    );
  }
});

// GET /api/admin/projects/:id
router.get("/projects/:id", async (req, res) => {
  try {
    const validation =
      adminIdSchema.safeParse(req.params.id);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid project ID",
      });

      return;
    }

    const project =
      await prisma.project.findUnique({
        where: {
          id: validation.data,
        },

        select: {
          ...projectSelect,
          latitude: true,
          longitude: true,
          youtubeVideoId: true,
        },
      });

    if (!project) {
      res.status(404).json({
        success: false,
        message: "Project not found",
        code: "PROJECT_NOT_FOUND",
      });

      return;
    }

    res.json({
      success: true,
      data: {
        project,
      },
    });
  } catch (error) {
    serverError(
      res,
      error,
      "retrieve project details",
    );
  }
});

// GET /api/admin/analytics
router.get("/analytics", async (req, res) => {
  try {
    const validation =
      adminAnalyticsQuerySchema.safeParse(req.query);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid analytics parameters",
        code: "VALIDATION_ERROR",
      });

      return;
    }

    const { days } = validation.data;

    // Use UTC calendar dates consistently.
    const today = new Date();
    today.setUTCHours(0, 0, 0, 0);

    const start = new Date(
      today.getTime() - (days - 1) * DAY_MS,
    );

    const end = new Date(
      today.getTime() + DAY_MS,
    );

    type DailyCount = {
      day: string;
      count: bigint | number;
    };

    const [
      users,
      projects,
      likes,
      comments,
      messages,
      projectStatuses,
      projectCategories,
      ratingDistribution,
      joinRequestStatuses,
    ] = await prisma.$transaction([
      prisma.$queryRaw<DailyCount[]>`
        SELECT
          DATE_FORMAT(createdAt, '%Y-%m-%d') AS day,
          COUNT(*) AS count
        FROM User
        WHERE createdAt >= ${start}
          AND createdAt < ${end}
        GROUP BY DATE_FORMAT(createdAt, '%Y-%m-%d')
      `,

      prisma.$queryRaw<DailyCount[]>`
        SELECT
          DATE_FORMAT(createdAt, '%Y-%m-%d') AS day,
          COUNT(*) AS count
        FROM Project
        WHERE createdAt >= ${start}
          AND createdAt < ${end}
        GROUP BY DATE_FORMAT(createdAt, '%Y-%m-%d')
      `,

      prisma.$queryRaw<DailyCount[]>`
        SELECT
          DATE_FORMAT(createdAt, '%Y-%m-%d') AS day,
          COUNT(*) AS count
        FROM \`Like\`
        WHERE createdAt >= ${start}
          AND createdAt < ${end}
        GROUP BY DATE_FORMAT(createdAt, '%Y-%m-%d')
      `,

      prisma.$queryRaw<DailyCount[]>`
        SELECT
          DATE_FORMAT(createdAt, '%Y-%m-%d') AS day,
          COUNT(*) AS count
        FROM Comment
        WHERE createdAt >= ${start}
          AND createdAt < ${end}
        GROUP BY DATE_FORMAT(createdAt, '%Y-%m-%d')
      `,

      prisma.$queryRaw<DailyCount[]>`
        SELECT
          DATE_FORMAT(createdAt, '%Y-%m-%d') AS day,
          COUNT(*) AS count
        FROM Message
        WHERE createdAt >= ${start}
          AND createdAt < ${end}
        GROUP BY DATE_FORMAT(createdAt, '%Y-%m-%d')
      `,

      prisma.project.groupBy({
        by: ["status"],
        _count: {
          _all: true,
        },
      }),

      prisma.project.groupBy({
        by: ["category"],
        _count: {
          _all: true,
        },
      }),

      prisma.rating.groupBy({
        by: ["score"],
        _count: {
          _all: true,
        },
      }),

      prisma.joinRequest.groupBy({
        by: ["status"],
        _count: {
          _all: true,
        },
      }),
    ]);

    function toMap(rows: DailyCount[]) {
      return new Map(
        rows.map((row) => [
          row.day,
          Number(row.count),
        ]),
      );
    }

    const userMap = toMap(users);
    const projectMap = toMap(projects);
    const likeMap = toMap(likes);
    const commentMap = toMap(comments);
    const messageMap = toMap(messages);

    const dailyActivity = Array.from(
      { length: days },
      (_, index) => {
        const date = new Date(
          start.getTime() + index * DAY_MS,
        ).toISOString().slice(0, 10);

        return {
          date,
          users: userMap.get(date) ?? 0,
          projects: projectMap.get(date) ?? 0,
          likes: likeMap.get(date) ?? 0,
          comments: commentMap.get(date) ?? 0,
          messages: messageMap.get(date) ?? 0,
        };
      },
    );

    res.json({
      success: true,

      data: {
        days,
        timezone: "UTC",

        dailyActivity,

        projectStatuses: projectStatuses.map(
          (item) => ({
            status: item.status,
            count: item._count._all,
          }),
        ),

        projectCategories: projectCategories.map(
          (item) => ({
            category: item.category,
            count: item._count._all,
          }),
        ),

        ratingDistribution: [1, 2, 3, 4, 5].map(
          (score) => ({
            score,
            count:
              ratingDistribution.find(
                (item) => item.score === score,
              )?._count._all ?? 0,
          }),
        ),

        joinRequestStatuses:
          joinRequestStatuses.map(
            (item) => ({
              status: item.status,
              count: item._count._all,
            }),
          ),

        generatedAt: new Date().toISOString(),
      },
    });
  } catch (error) {
    serverError(
      res,
      error,
      "retrieve analytics",
    );
  }
});

export default router;