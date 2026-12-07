import type {
  Request,
  Response,
  NextFunction,
} from "express";

import bcrypt from "bcrypt";

import { prisma } from "../lib/prisma";

export async function preventSuspendedLogin(
  req: Request,
  res: Response,
  next: NextFunction,
): Promise<void> {
  const identifier = req.body?.identifier;
  const password = req.body?.password;

  // Preserve existing login validation.
  if (
    typeof identifier !== "string" ||
    typeof password !== "string" ||
    !identifier.trim() ||
    !password ||
    identifier.length > 191 ||
    password.length > 72
  ) {
    next();
    return;
  }

  try {
    const normalizedIdentifier =
      identifier.trim().toLowerCase();

    const user = await prisma.user.findFirst({
      where: {
        isSuspended: true,
        OR: [
          { email: normalizedIdentifier },
          { username: normalizedIdentifier },
        ],
      },
      select: {
        passwordHash: true,
      },
    });

    // Allow the existing login handler to process
    // active accounts and invalid credentials.
    if (!user) {
      next();
      return;
    }

    const validPassword = await bcrypt.compare(
      password,
      user.passwordHash,
    );

    if (!validPassword) {
      next();
      return;
    }

    res.status(403).json({
      success: false,
      code: "ACCOUNT_SUSPENDED",
      message:
        "Your account has been suspended. Please contact an administrator.",
    });
  } catch (error) {
    console.error("Login moderation error:", error);

    res.status(500).json({
      success: false,
      code: "LOGIN_MODERATION_ERROR",
      message: "Unable to process login. Please try again.",
    });
  }
}