import type {
  Response,
  NextFunction,
} from "express";

import type {
  AuthenticatedRequest,
} from "./auth.middleware";

import { prisma } from "../lib/prisma";

// Must run after authenticate and requireVerifiedEmail.
export async function requireAdmin(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): Promise<void> {
  if (!req.userId) {
    res.status(401).json({
      success: false,
      message: "Authentication is required",
      code: "AUTHENTICATION_REQUIRED",
    });

    return;
  }

  try {
    const user = await prisma.user.findUnique({
      where: {
        id: req.userId,
      },
      select: {
        id: true,
        role: true,
        isEmailVerified: true,
      },
    });

    if (!user) {
      res.status(401).json({
        success: false,
        message: "User account no longer exists",
        code: "USER_NOT_FOUND",
      });

      return;
    }

    if (!user.isEmailVerified) {
      res.status(403).json({
        success: false,
        message: "Email verification is required",
        code: "EMAIL_VERIFICATION_REQUIRED",
      });

      return;
    }

    if (user.role !== "ADMIN") {
      res.status(403).json({
        success: false,
        message: "Administrator access is required",
        code: "ADMIN_ACCESS_REQUIRED",
      });

      return;
    }

    next();
  } catch (error) {
    console.error(
      "Admin authorization error:",
      error,
    );

    res.status(500).json({
      success: false,
      message: "Unable to authorize administrator",
      code: "ADMIN_AUTHORIZATION_ERROR",
    });
  }
}