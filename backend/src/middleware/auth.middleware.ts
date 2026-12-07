import type {
  Request,
  Response,
  NextFunction,
} from "express";

import { verifyAuthToken } from "../config/auth";
import { prisma } from "../lib/prisma";

export interface AuthenticatedRequest extends Request {
  userId?: string;
  userEmail?: string;
  isEmailVerified?: boolean;
}

// Validate the JWT and retrieve current user information.
export async function authenticate(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const authHeader = req.headers.authorization;

  // Check whether an authentication token was provided.
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    res.status(401).json({
      success: false,
      message: "Authentication token is required",
    });

    return;
  }

  const token = authHeader.substring(7).trim();

  if (!token) {
    res.status(401).json({
      success: false,
      message: "Authentication token is required",
    });

    return;
  }

  // Validate the JWT separately from database operations.
  let payload: ReturnType<typeof verifyAuthToken>;

  try {
    payload = verifyAuthToken(token);
  } catch {
    res.status(401).json({
      success: false,
      message: "Invalid or expired authentication token",
    });

    return;
  }

  try {
    // Retrieve the latest user information from the database.
    const user = await prisma.user.findUnique({
      where: {
        id: payload.userId,
      },
      select: {
        id: true,
        email: true,
        isEmailVerified: true,
        isSuspended: true,
      },
    });

    // Ensure that the authenticated account still exists.
    if (!user) {
      res.status(401).json({
        success: false,
        message: "User account no longer exists",
      });

      return;
    }

    // Prevent suspended accounts from accessing protected APIs.
    if (user.isSuspended) {
      res.status(403).json({
        success: false,
        code: "ACCOUNT_SUSPENDED",
        message:
          "Your account has been suspended. Please contact an administrator.",
      });

      return;
    }

    // Attach authenticated user information to the request.
    req.userId = user.id;
    req.userEmail = user.email;
    req.isEmailVerified = user.isEmailVerified;
  } catch (error) {
    console.error("Authentication database error:", error);

    res.status(500).json({
      success: false,
      message: "Unable to authenticate user. Please try again.",
    });

    return;
  }

  next();
}

// Restrict protected features to users with verified email addresses.
// This middleware must run after authenticate.
export function requireVerifiedEmail(
  req: AuthenticatedRequest,
  res: Response,
  next: NextFunction,
): void {
  // Ensure authentication middleware has run successfully.
  if (!req.userId) {
    res.status(401).json({
      success: false,
      message: "Authentication is required",
    });

    return;
  }

  // Prevent unverified users from accessing protected features.
  if (req.isEmailVerified !== true) {
    res.status(403).json({
      success: false,
      message: "Please verify your email address to continue",
      code: "EMAIL_VERIFICATION_REQUIRED",
    });

    return;
  }

  next();
}