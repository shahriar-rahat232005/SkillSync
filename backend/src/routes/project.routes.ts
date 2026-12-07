import { Router } from "express";
import type { Prisma } from "../generated/prisma/client";
import { ProjectCategory, ProjectStatus } from "../generated/prisma/enums";
import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requireVisibleProject,
} from "../middleware/project-moderation.middleware";

import {
  createProjectSchema,
  updateProjectSchema,
  updateProjectStatusSchema,
} from "../validators/project.validator";

import {
  createActivityNotification,
  publishActivityNotification,
} from "../services/notification.service";

import {
  deleteMediaSafely,
} from "../services/cloudinary.service";

const router = Router();

const publicProjectOmit = {
  isHidden: true,
  moderationReason: true,
  hiddenAt: true,
} as const;

// Create a new project.
router.post(
  "/",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation = createProjectSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid project information",
          errors: validation.error.flatten().fieldErrors,
        });
        return;
      }

      const {
        title,
        description,
        category,
        skills,
        location,
        latitude,
        longitude,
        youtubeVideoId,
        teamSize,
        deadline,
      } = validation.data;

      if (deadline && new Date(deadline).getTime() <= Date.now()) {
        res.status(400).json({
          success: false,
          message: "Project deadline must be in the future",
        });
        return;
      }

      const project = await prisma.project.create({
        data: {
          title,
          description,
          category,
          location: location || null,
          latitude: latitude ?? null,
          longitude: longitude ?? null,
          youtubeVideoId: youtubeVideoId ?? null,
          teamSize,
          deadline: deadline ? new Date(deadline) : null,
          ownerId: req.userId!,
          requiredSkills: {
            create: skills.map((skillName) => ({
              skillName,
            })),
          },
        },
        omit: publicProjectOmit,
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
              profileImageUrl: true,
            },
          },
          requiredSkills: true,
        },
      });

      res.status(201).json({
        success: true,
        message: "Project created successfully",
        data: {
          project,
        },
      });
    } catch (error) {
      console.error("Create project error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred while creating the project",
      });
    }
  },
);

// Discover visible projects.
router.get(
  "/",
  authenticate,
  requireVerifiedEmail,
  async (req, res) => {
    try {
      const page = Math.max(1, Number(req.query.page) || 1);
      const limit = Math.min(50, Math.max(1, Number(req.query.limit) || 10));

      const category =
        typeof req.query.category === "string"
          ? req.query.category
          : undefined;

      const search =
        typeof req.query.search === "string"
          ? req.query.search.trim()
          : undefined;

      const location =
        typeof req.query.location === "string"
          ? req.query.location.trim()
          : undefined;

      const skills =
        typeof req.query.skills === "string"
          ? req.query.skills
              .split(",")
              .map((skill) => skill.trim())
              .filter(Boolean)
          : [];

      if (
        category &&
        !Object.values(ProjectCategory).includes(
          category as ProjectCategory,
        )
      ) {
        res.status(400).json({
          success: false,
          message: "Invalid project category",
        });
        return;
      }

      const where: Prisma.ProjectWhereInput = {
        status: ProjectStatus.OPEN,
        isHidden: false,

        ...(category
          ? { category: category as ProjectCategory }
          : {}),

        ...(search
          ? {
              OR: [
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
              ],
            }
          : {}),

        ...(location
          ? {
              location: {
                contains: location,
              },
            }
          : {}),

        ...(skills.length > 0
          ? {
              requiredSkills: {
                some: {
                  skillName: {
                    in: skills,
                  },
                },
              },
            }
          : {}),
      };

      const projects = await prisma.project.findMany({
        where,
        omit: publicProjectOmit,
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
              profileImageUrl: true,
            },
          },
          requiredSkills: true,
          _count: {
            select: {
              joinRequests: true,
            },
          },
        },
        orderBy: {
          createdAt: "desc",
        },
        skip: (page - 1) * limit,
        take: limit,
      });

      const totalProjects = await prisma.project.count({
        where,
      });

      res.status(200).json({
        success: true,
        message: "Projects retrieved successfully",
        data: {
          projects,
          pagination: {
            currentPage: page,
            pageSize: limit,
            totalProjects,
            totalPages: Math.ceil(totalProjects / limit),
          },
        },
      });
    } catch (error) {
      console.error("Get projects error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred while retrieving projects",
      });
    }
  },
);

// Get visible owned projects and optionally accepted collaborations.
router.get(
  "/my",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const page = Math.max(1, Number(req.query.page) || 1);
      const limit = Math.min(
        50,
        Math.max(1, Number(req.query.limit) || 10),
      );

      const userId = req.userId!;
      const includeCollaborations =
        req.query.includeCollaborations === "true";

      const where: Prisma.ProjectWhereInput = includeCollaborations
        ? {
            isHidden: false,
            OR: [
              { ownerId: userId },
              {
                joinRequests: {
                  some: {
                    userId,
                    status: "ACCEPTED",
                  },
                },
              },
            ],
          }
        : {
            ownerId: userId,
            isHidden: false,
          };

      const projects = await prisma.project.findMany({
        where,
        omit: publicProjectOmit,
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
              profileImageUrl: true,
            },
          },
          requiredSkills: true,
          _count: {
            select: {
              joinRequests: true,
            },
          },
        },
        orderBy: [
          { createdAt: "desc" },
          { id: "desc" },
        ],
        skip: (page - 1) * limit,
        take: limit,
      });

      const totalProjects = await prisma.project.count({
        where,
      });

      res.status(200).json({
        success: true,
        message: "Your projects retrieved successfully",
        data: {
          projects,
          pagination: {
            currentPage: page,
            pageSize: limit,
            totalProjects,
            totalPages: Math.ceil(totalProjects / limit),
          },
        },
      });
    } catch (error) {
      console.error("Get my projects error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while retrieving your projects",
      });
    }
  },
);

// Get visible project details.
router.get(
  "/:id",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req, res) => {
    try {
      const project = await prisma.project.findUnique({
        where: {
          id: req.params.id as string,
          isHidden: false,
        },
        omit: publicProjectOmit,
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
              profileImageUrl: true,
            },
          },
          requiredSkills: true,
          _count: {
            select: {
              joinRequests: true,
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

      res.status(200).json({
        success: true,
        message: "Project details retrieved successfully",
        data: { project },
      });
    } catch (error) {
      console.error("Get project details error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred",
      });
    }
  },
);

// Lifecycle errors are returned without exposing database details.
class ProjectLifecycleError extends Error {
  constructor(
    public readonly statusCode: number,
    message: string,
  ) {
    super(message);
  }
}

// Serialize project mutations with join-request acceptance
// and administrative visibility changes.
async function lockProject(
  tx: Prisma.TransactionClient,
  projectId: string,
) {
  const rows = await tx.$queryRaw<Array<{ id: string }>>`
    SELECT id
    FROM Project
    WHERE id = ${projectId}
    FOR UPDATE
  `;

  if (!rows.length) {
    throw new ProjectLifecycleError(
      404,
      "Project not found",
    );
  }

  const project = await tx.project.findUnique({
    where: {
      id: projectId,
      isHidden: false,
    },
  });

  if (!project) {
    throw new ProjectLifecycleError(
      404,
      "Project not found",
    );
  }

  return project;
}

// Change project status (owner only).
router.patch(
  "/:id/status",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    const validation =
      updateProjectStatusSchema.safeParse(req.body);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid project status",
      });
      return;
    }

    try {
      const { project, notifications } =
        await prisma.$transaction(async (tx) => {
          const notifications:
            Awaited<ReturnType<typeof createActivityNotification>>[] = [];

          const current = await lockProject(
            tx,
            req.params.id as string,
          );

          if (current.ownerId !== req.userId) {
            throw new ProjectLifecycleError(
              403,
              "Only the project owner can change its status",
            );
          }

          const next = validation.data.status;

          if (next !== current.status) {
            const allowed =
              (current.status === ProjectStatus.OPEN &&
                (
                  next === ProjectStatus.IN_PROGRESS ||
                  next === ProjectStatus.CANCELLED
                )) ||
              (current.status === ProjectStatus.IN_PROGRESS &&
                (
                  next === ProjectStatus.COMPLETED ||
                  next === ProjectStatus.CANCELLED
                ));

            if (!allowed) {
              throw new ProjectLifecycleError(
                409,
                "Invalid project status transition",
              );
            }

            if (
              next === ProjectStatus.IN_PROGRESS ||
              next === ProjectStatus.COMPLETED
            ) {
              const count = await tx.joinRequest.count({
                where: {
                  projectId: current.id,
                  status: "ACCEPTED",
                },
              });

              if (count === 0) {
                throw new ProjectLifecycleError(
                  409,
                  "At least one accepted collaborator is required",
                );
              }
            }

            const members = await tx.joinRequest.findMany({
              where: {
                projectId: current.id,
                status: "ACCEPTED",
              },
              select: {
                userId: true,
              },
            });

            for (const member of members) {
              notifications.push(
                await createActivityNotification(tx, {
                  type: "PROJECT_STATUS_CHANGED",
                  title: "Project status changed",
                  content:
                    `${current.title} is now ${next.toLowerCase().replaceAll("_", " ")}.`,
                  recipientId: member.userId,
                  actorId: current.ownerId,
                  projectId: current.id,
                }),
              );
            }

            await tx.project.update({
              where: {
                id: current.id,
              },
              data: {
                status: next,
              },
            });

            if (
              next === ProjectStatus.IN_PROGRESS ||
              next === ProjectStatus.CANCELLED
            ) {
              const pending = await tx.joinRequest.findMany({
                where: {
                  projectId: current.id,
                  status: "PENDING",
                },
                select: {
                  userId: true,
                },
              });

              for (const request of pending) {
                notifications.push(
                  await createActivityNotification(tx, {
                    type: "JOIN_REQUEST_REJECTED",
                    title: "Join request closed",
                    content:
                      `Your request to join ${current.title} was rejected because the project is no longer open.`,
                    recipientId: request.userId,
                    actorId: current.ownerId,
                    projectId: current.id,
                  }),
                );
              }

              await tx.joinRequest.updateMany({
                where: {
                  projectId: current.id,
                  status: "PENDING",
                },
                data: {
                  status: "REJECTED",
                },
              });
            }
          }

          const project = await tx.project.findUniqueOrThrow({
            where: {
              id: current.id,
            },
            omit: publicProjectOmit,
            include: {
              owner: {
                select: {
                  id: true,
                  fullName: true,
                  username: true,
                  profileImageUrl: true,
                },
              },
              requiredSkills: true,
            },
          });

          return {
            project,
            notifications,
          };
        });

      notifications.forEach(publishActivityNotification);

      res.status(200).json({
        success: true,
        message: "Project status updated successfully",
        data: {
          project,
        },
      });
    } catch (error) {
      if (error instanceof ProjectLifecycleError) {
        res.status(error.statusCode).json({
          success: false,
          message: error.message,
        });
        return;
      }

      console.error("Update project status error:", error);

      res.status(500).json({
        success: false,
        message: "Unable to update project status",
      });
    }
  },
);

// Update a visible project.
router.patch(
  "/:id",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        updateProjectSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid project information",
          errors: validation.error.flatten().fieldErrors,
        });
        return;
      }

      const {
        skills,
        deadline,
        ...projectFields
      } = validation.data;

      if (
        deadline &&
        new Date(deadline).getTime() <= Date.now()
      ) {
        res.status(400).json({
          success: false,
          message: "Project deadline must be in the future",
        });
        return;
      }

      const project = await prisma.$transaction(async (tx) => {
        const existingProject = await lockProject(
          tx,
          req.params.id as string,
        );

        if (existingProject.ownerId !== req.userId) {
          throw new ProjectLifecycleError(
            403,
            "You are not authorized to update this project",
          );
        }

        if (
          existingProject.status === ProjectStatus.COMPLETED ||
          existingProject.status === ProjectStatus.CANCELLED
        ) {
          throw new ProjectLifecycleError(
            409,
            "Closed projects cannot be edited",
          );
        }

        if (projectFields.teamSize !== undefined) {
          const accepted = await tx.joinRequest.count({
            where: {
              projectId: existingProject.id,
              status: "ACCEPTED",
            },
          });

          if (projectFields.teamSize < accepted + 1) {
            throw new ProjectLifecycleError(
              409,
              "Team size cannot be smaller than the current team",
            );
          }
        }

        if (skills !== undefined) {
          await tx.projectSkill.deleteMany({
            where: {
              projectId: existingProject.id,
            },
          });

          await tx.projectSkill.createMany({
            data: skills.map((skillName) => ({
              projectId: existingProject.id,
              skillName,
            })),
          });
        }

        return tx.project.update({
          where: {
            id: existingProject.id,
          },
          data: {
            ...projectFields,
            ...(deadline !== undefined
              ? {
                  deadline: deadline
                    ? new Date(deadline)
                    : null,
                }
              : {}),
          },
          omit: publicProjectOmit,
          include: {
            owner: {
              select: {
                id: true,
                fullName: true,
                username: true,
                profileImageUrl: true,
              },
            },
            requiredSkills: true,
          },
        });
      });

      res.status(200).json({
        success: true,
        message: "Project updated successfully",
        data: {
          project,
        },
      });
    } catch (error) {
      if (error instanceof ProjectLifecycleError) {
        res.status(error.statusCode).json({
          success: false,
          message: error.message,
        });
        return;
      }

      console.error("Update project error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred while updating the project",
      });
    }
  },
);

// Delete a visible project.
router.delete(
  "/:id",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const media = await prisma.$transaction(async (tx) => {
        const project = await lockProject(
          tx,
          req.params.id as string,
        );

        if (project.ownerId !== req.userId) {
          throw new ProjectLifecycleError(
            403,
            "You are not authorized to delete this project",
          );
        }

        if (project.status === ProjectStatus.COMPLETED) {
          throw new ProjectLifecycleError(
            409,
            "Completed projects cannot be deleted",
          );
        }

        const attachments =
          await tx.projectAttachment.findMany({
            where: {
              projectId: project.id,
            },
            select: {
              publicId: true,
              resourceType: true,
            },
          });

        await tx.project.delete({
          where: {
            id: project.id,
          },
        });

        return {
          coverPublicId: project.coverImagePublicId,
          attachments,
        };
      });

      // Delete cloud assets only after the database transaction commits.
      await deleteMediaSafely(media.coverPublicId);

      for (const attachment of media.attachments) {
        if (
          attachment.resourceType === "image" ||
          attachment.resourceType === "raw"
        ) {
          await deleteMediaSafely(
            attachment.publicId,
            attachment.resourceType,
          );
        } else {
          console.error(
            "Unknown attachment resource type:",
            attachment.publicId,
          );
        }
      }

      res.status(200).json({
        success: true,
        message: "Project deleted successfully",
      });
    } catch (error) {
      if (error instanceof ProjectLifecycleError) {
        res.status(error.statusCode).json({
          success: false,
          message: error.message,
        });
        return;
      }

      console.error("Delete project error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred while deleting the project",
      });
    }
  },
);

export default router;