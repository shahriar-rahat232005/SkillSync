import { GraphQLError } from "graphql";
import { z } from "zod";

import { prisma } from "../lib/prisma";

import type {
  Prisma,
} from "../generated/prisma/client";

import type {
  GraphQLContext,
} from "./context";

const paginationSchema = z.object({
  page: z.number().int().min(1).max(10000),
  limit: z.number().int().min(1).max(50),
});

const projectFilterSchema = z.object({
  search: z.string().trim().max(191).nullish(),

  category: z.enum([
    "RESEARCH",
    "PROGRAMMING",
    "ACADEMIC",
    "STARTUP",
    "CREATIVE",
    "TECHNICAL",
    "OTHER",
  ]).nullish(),

  skills: z.array(
    z.string().trim().min(1).max(100),
  ).max(20).nullish(),

  location: z.string().trim().max(191).nullish(),
});

const projectIdSchema = z.string()
  .trim()
  .min(1)
  .max(191);

interface PaginationArguments {
  page?: number | null;
  limit?: number | null;
}

interface ProjectArguments
  extends PaginationArguments {
  filter?: unknown;
}

const projectSelect = {
  id: true,
  title: true,
  description: true,
  category: true,
  status: true,
  location: true,
  teamSize: true,
  deadline: true,
  latitude: true,
  longitude: true,
  youtubeVideoId: true,
  coverImageUrl: true,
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
    orderBy: {
      skillName: "asc",
    },
  },

  _count: {
    select: {
      joinRequests: true,
      likes: true,
      comments: true,
    },
  },
} satisfies Prisma.ProjectSelect;

function badInput(message: string): never {
  throw new GraphQLError(message, {
    extensions: {
      code: "BAD_USER_INPUT",
    },
  });
}

function parsePagination(
  args: PaginationArguments,
) {
  const result = paginationSchema.safeParse({
    page: args.page ?? 1,
    limit: args.limit ?? 10,
  });

  if (!result.success) {
    return badInput(
      "Page must be between 1 and 10000, " +
      "and limit must be between 1 and 50.",
    );
  }

  return result.data;
}

function buildPagination(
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

// All regular GraphQL project listings exclude
// projects hidden by an administrator.
async function getProjectPage(
  where: Prisma.ProjectWhereInput,
  page: number,
  limit: number,
) {
  const visibleWhere: Prisma.ProjectWhereInput = {
    AND: [
      where,
      { isHidden: false },
    ],
  };

  const [projects, total] =
    await prisma.$transaction([
      prisma.project.findMany({
        where: visibleWhere,
        select: projectSelect,

        orderBy: [
          { createdAt: "desc" },
          { id: "desc" },
        ],

        skip: (page - 1) * limit,
        take: limit,
      }),

      prisma.project.count({
        where: visibleWhere,
      }),
    ]);

  return {
    projects,
    pagination: buildPagination(
      page,
      limit,
      total,
    ),
  };
}

export const resolvers = {
  Query: {
    me: async (
      _parent: unknown,
      _args: unknown,
      context: GraphQLContext,
    ) => {
      const user = await prisma.user.findUnique({
        where: {
          id: context.userId,
        },

        select: {
          id: true,
          fullName: true,
          username: true,
          email: true,
          phone: true,
          role: true,
          isEmailVerified: true,
          isPhoneVerified: true,
          isSuspended: true,
          profileImageUrl: true,
          createdAt: true,

          userSkills: {
            select: {
              skillName: true,
            },
            orderBy: {
              skillName: "asc",
            },
          },
        },
      });

      if (!user) {
        throw new GraphQLError(
          "User account no longer exists",
          {
            extensions: {
              code: "UNAUTHENTICATED",
            },
          },
        );
      }

      if (user.isSuspended) {
        throw new GraphQLError(
          "Your account has been suspended.",
          {
            extensions: {
              code: "ACCOUNT_SUSPENDED",
            },
          },
        );
      }

      const {
        userSkills,
        isSuspended: _isSuspended,
        ...profile
      } = user;

      return {
        ...profile,
        skills: userSkills.map(
          (skill) => skill.skillName,
        ),
      };
    },

    projects: async (
      _parent: unknown,
      args: ProjectArguments,
      _context: GraphQLContext,
    ) => {
      const { page, limit } =
        parsePagination(args);

      const result =
        projectFilterSchema.safeParse(
          args.filter ?? {},
        );

      if (!result.success) {
        return badInput(
          "Invalid project filters.",
        );
      }

      const filter = result.data;

      const conditions:
        Prisma.ProjectWhereInput[] = [];

      if (filter.search) {
        conditions.push({
          OR: [
            {
              title: {
                contains: filter.search,
              },
            },
            {
              description: {
                contains: filter.search,
              },
            },
          ],
        });
      }

      if (filter.category) {
        conditions.push({
          category: filter.category,
        });
      }

      if (filter.location) {
        conditions.push({
          location: {
            contains: filter.location,
          },
        });
      }

      if (filter.skills?.length) {
        const skills = [
          ...new Set(filter.skills),
        ];

        conditions.push({
          requiredSkills: {
            some: {
              skillName: {
                in: skills,
              },
            },
          },
        });
      }

      const where: Prisma.ProjectWhereInput = {
        status: "OPEN",
        isHidden: false,
        AND: conditions,
      };

      return getProjectPage(
        where,
        page,
        limit,
      );
    },

    project: async (
      _parent: unknown,
      args: { id: string },
      _context: GraphQLContext,
    ) => {
      const result =
        projectIdSchema.safeParse(args.id);

      if (!result.success) {
        return badInput(
          "Invalid project ID.",
        );
      }

      // Hidden projects are treated as unavailable.
      return prisma.project.findUnique({
        where: {
          id: result.data,
          isHidden: false,
        },
        select: projectSelect,
      });
    },

    savedProjects: async (
      _parent: unknown,
      args: PaginationArguments,
      context: GraphQLContext,
    ) => {
      const { page, limit } =
        parsePagination(args);

      return getProjectPage(
        {
          isHidden: false,
          bookmarks: {
            some: {
              userId: context.userId,
            },
          },
        },
        page,
        limit,
      );
    },

    mySkills: async (
      _parent: unknown,
      _args: unknown,
      context: GraphQLContext,
    ) => {
      const skills =
        await prisma.userSkill.findMany({
          where: {
            userId: context.userId,
          },
          select: {
            skillName: true,
          },
          orderBy: {
            skillName: "asc",
          },
        });

      return skills.map(
        (skill) => skill.skillName,
      );
    },
  },

  UserProfile: {
    createdAt: (
      parent: { createdAt: Date },
    ) => parent.createdAt.toISOString(),
  },

  Project: {
    createdAt: (
      parent: { createdAt: Date },
    ) => parent.createdAt.toISOString(),

    updatedAt: (
      parent: { updatedAt: Date },
    ) => parent.updatedAt.toISOString(),

    deadline: (
      parent: { deadline: Date | null },
    ) => parent.deadline?.toISOString() ?? null,
  },
};