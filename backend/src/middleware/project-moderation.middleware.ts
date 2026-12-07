import type {
  Response,
  NextFunction,
} from "express";

import { prisma } from "../lib/prisma";

import type {
  AuthenticatedRequest,
} from "./auth.middleware";

// Prevent access to projects hidden by an administrator.
export async function requireVisibleProject(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const projectId = req.params.id;

  // Validate the project identifier.
  if (
    typeof projectId !== "string" ||
    !projectId.trim() ||
    projectId.length > 191
  ) {
    res.status(400).json({
      success: false,
      code: "INVALID_PROJECT_ID",
      message: "Invalid project ID",
    });

    return;
  }

  try {
    const project = await prisma.project.findUnique({
      where: {
        id: projectId,
        isHidden: false,
      },
      select: {
        id: true,
      },
    });

    // Hidden and nonexistent projects return the same response.
    if (!project) {
      res.status(404).json({
        success: false,
        code: "PROJECT_NOT_FOUND",
        message: "Project not found",
      });

      return;
    }

    next();
  } catch (error) {
    console.error(
      "Project visibility verification error:",
      error,
    );

    res.status(500).json({
      success: false,
      code: "PROJECT_VISIBILITY_ERROR",
      message: "Unable to verify project availability",
    });
  }
}