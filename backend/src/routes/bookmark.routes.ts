import { Router } from "express";
import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requireVisibleProject,
} from "../middleware/project-moderation.middleware";

const router = Router();

// 1. Bookmark a project.
router.post(
  "/projects/:id/bookmark",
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
        select: { id: true },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const bookmark = await prisma.bookmark.create({
        data: {
          userId,
          projectId,
        },
      });

      res.status(201).json({
        success: true,
        message: "Project bookmarked successfully",
        data: {
          bookmark,
          isBookmarked: true,
        },
      });
    } catch (error) {
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "P2002"
      ) {
        res.status(409).json({
          success: false,
          message: "You have already bookmarked this project",
        });
        return;
      }

      console.error("Create bookmark error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while bookmarking the project",
      });
    }
  },
);

// 2. Remove a bookmarked project.
router.delete(
  "/projects/:id/bookmark",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;
      const userId = req.userId!;

      const result = await prisma.bookmark.deleteMany({
        where: {
          userId,
          projectId,
          project: {
            isHidden: false,
          },
        },
      });

      if (result.count === 0) {
        res.status(404).json({
          success: false,
          message: "Bookmark not found",
        });
        return;
      }

      res.status(200).json({
        success: true,
        message: "Bookmark removed successfully",
        data: {
          isBookmarked: false,
        },
      });
    } catch (error) {
      console.error("Remove bookmark error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while removing the bookmark",
      });
    }
  },
);

// 3. Get all visible bookmarked projects.
router.get(
  "/bookmarks/me",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const bookmarks = await prisma.bookmark.findMany({
        where: {
          userId: req.userId!,
          project: {
            isHidden: false,
          },
        },
        include: {
          project: {
            omit: {
              moderationReason: true,
              hiddenAt: true,
              isHidden: true,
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
              _count: {
                select: {
                  joinRequests: true,
                },
              },
            },
          },
        },
        orderBy: {
          createdAt: "desc",
        },
      });

      const projects = bookmarks.map(
        (bookmark) => bookmark.project,
      );

      res.status(200).json({
        success: true,
        message: "Bookmarked projects retrieved successfully",
        data: {
          projects,
          totalBookmarks: bookmarks.length,
        },
      });
    } catch (error) {
      console.error("Get bookmarks error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while retrieving bookmarks",
      });
    }
  },
);

// 4. Check whether a visible project is bookmarked.
router.get(
  "/projects/:id/bookmark",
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
        select: { id: true },
      });

      if (!project) {
        res.status(404).json({
          success: false,
          message: "Project not found",
        });
        return;
      }

      const bookmark = await prisma.bookmark.findUnique({
        where: {
          userId_projectId: {
            userId,
            projectId,
          },
        },
      });

      res.status(200).json({
        success: true,
        message: "Bookmark status retrieved successfully",
        data: {
          isBookmarked: bookmark !== null,
        },
      });
    } catch (error) {
      console.error("Check bookmark error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while checking bookmark status",
      });
    }
  },
);

export default router;