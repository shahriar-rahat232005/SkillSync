
import { Router } from "express";
import { ProjectCategory, ProjectStatus } from "../generated/prisma/enums";
import { prisma } from "../lib/prisma";
import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";
import {
  createProjectSchema,
  updateProjectSchema,
} from "../validators/project.validator";

const router = Router();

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
          teamSize,
          deadline: deadline ? new Date(deadline) : null,
          ownerId: req.userId!,
          requiredSkills: {
            create: skills.map((skillName) => ({
              skillName,
            })),
          },
        },
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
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

// Discover projects.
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

      // Get location filter.
      const location =
        typeof req.query.location === "string"
          ? req.query.location.trim()
          : undefined;

      // Get selected skills.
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

      // Build project filters.
      const where = {
        status: ProjectStatus.OPEN,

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
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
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

// Get projects created by the logged-in user.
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

      const where = {
        ownerId: req.userId!,
      };

      const projects = await prisma.project.findMany({
        where,
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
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

// Get project details.
router.get(
  "/:id",
  authenticate,
  requireVerifiedEmail,
  async (req, res) => {
    try {
      const project = await prisma.project.findUnique({
        where: { id: req.params.id as string },
        include: {
          owner: {
            select: {
              id: true,
              fullName: true,
              username: true,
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

// Update a project.
router.patch(
  "/:id",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation = updateProjectSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid project information",
          errors: validation.error.flatten().fieldErrors,
        });
        return;
      }

      const existingProject = await prisma.project.findUnique({
        where: { id: req.params.id as string },
      });

      if (!existingProject) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      if (existingProject.ownerId !== req.userId) {
        res.status(403).json({
          success: false,
          message: "You are not authorized to update this project",
        });
        return;
      }

      const { skills, deadline, ...projectFields } = validation.data;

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
        if (skills !== undefined) {
          await tx.projectSkill.deleteMany({
            where: { projectId: existingProject.id },
          });

          await tx.projectSkill.createMany({
            data: skills.map((skillName) => ({
              projectId: existingProject.id,
              skillName,
            })),
          });
        }

        return tx.project.update({
          where: { id: existingProject.id },
          data: {
            ...projectFields,
            ...(deadline !== undefined
              ? { deadline: deadline ? new Date(deadline) : null }
              : {}),
          },
          include: {
            owner: {
              select: {
                id: true,
                fullName: true,
                username: true,
              },
            },
            requiredSkills: true,
          },
        });
      });

      res.status(200).json({
        success: true,
        message: "Project updated successfully",
        data: { project },
      });
    } catch (error) {
      console.error("Update project error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred while updating the project",
      });
    }
  },
);

// Delete a project.
router.delete(
  "/:id",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const project = await prisma.project.findUnique({
        where: { id: req.params.id as string },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      if (project.ownerId !== req.userId) {
        res.status(403).json({
          success: false,
          message: "You are not authorized to delete this project",
        });
        return;
      }

      await prisma.project.delete({
        where: { id: project.id },
      });

      res.status(200).json({
        success: true,
        message: "Project deleted successfully",
      });
    } catch (error) {
      console.error("Delete project error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred while deleting the project",
      });
    }
  },
);

export default router;
