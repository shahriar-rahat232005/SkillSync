import { Router } from "express";
import bcrypt from "bcrypt";
import { Prisma } from "../generated/prisma/client";
import { prisma } from "../lib/prisma";
import { disconnectUserSockets } from "../sockets/socket";
import { generateAuthToken } from "../config/auth";
import {
  checkUsernameSchema,
  loginSchema,
  registerSchema,
  requestEmailVerificationSchema,
  verifyEmailOtpSchema,
} from "../validators/auth.validator";
import {
  requestPasswordReset,
  verifyPasswordResetCode,
  resetPassword,
} from "../services/password-reset.service";
import { createRateLimiter } from "../middleware/rate-limit.middleware";
import {
  authenticate,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requestEmailVerification,
  verifyEmailVerification,
} from "../services/email-verification.service";

const router = Router();
const usernameRateLimiter = createRateLimiter({
  windowMs: 60 * 1000,
  maxRequests: 60,
  message: "Too many username checks. Please try again later.",
});


// Email verification request IP rate limiter.
const emailRequestIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 20,
  keyType: "ip",
  message:
    "Too many email verification requests from this network. Please try again later.",
});

// Email verification request account rate limiter.
const emailRequestUserRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 5,
  keyType: "user",
  message:
    "Too many email verification requests. Please try again later.",
});

// Email OTP verification IP rate limiter.
const emailVerifyIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 60,
  keyType: "ip",
  message:
    "Too many verification attempts from this network. Please try again later.",
});

// Email OTP verification account rate limiter.
const emailVerifyUserRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 20,
  keyType: "user",
  message:
    "Too many verification attempts. Please try again later.",
});


// Public authentication and credential-change rate limiters.
const registerIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 10,
  keyType: "ip",
  message: "Too many requests. Please try again later.",
});

const loginIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 30,
  keyType: "ip",
  message: "Too many requests. Please try again later.",
});

const loginIdentifierRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 10,
  keyType: "identifier",
  message: "Too many requests. Please try again later.",
});

const forgotPasswordIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 10,
  keyType: "ip",
  message: "Too many requests. Please try again later.",
});

const forgotPasswordEmailRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 5,
  keyType: "email",
  message: "Too many requests. Please try again later.",
});

const verifyResetIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 30,
  keyType: "ip",
  message: "Too many requests. Please try again later.",
});

const verifyResetEmailRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 10,
  keyType: "email",
  message: "Too many requests. Please try again later.",
});

const resetPasswordIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 20,
  keyType: "ip",
  message: "Too many requests. Please try again later.",
});

const resetPasswordEmailRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 10,
  keyType: "email",
  message: "Too many requests. Please try again later.",
});

const changePasswordIpRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 30,
  keyType: "ip",
  message: "Too many requests. Please try again later.",
});

const changePasswordUserRateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  maxRequests: 10,
  keyType: "user",
  message: "Too many requests. Please try again later.",
});

// Check whether a username is available.
router.get("/check-username", usernameRateLimiter, async (req, res) => {
  res.setHeader("Cache-Control", "no-store");

  try {
    const validation = checkUsernameSchema.safeParse(req.query);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid username",
        errors: validation.error.issues.map((issue) => ({
          field: issue.path.join("."),
          message: issue.message,
        })),
      });

      return;
    }

    const username = validation.data.username.toLowerCase();

    const existingUser = await prisma.user.findUnique({
      where: { username },
      select: { id: true },
    });

    res.status(200).json({
      success: true,
      data: {
        username,
        available: existingUser === null,
      },
    });
  } catch (error) {
    console.error("Username availability error:", error);

    res.status(500).json({
      success: false,
      message:
        "Unable to check username availability. Please try again later.",
    });
  }
});

// Register a new user.
router.post("/register", registerIpRateLimiter, async (req, res) => {
  res.setHeader("Cache-Control", "no-store");
  try {
    const validation = registerSchema.safeParse(req.body);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid registration data",
        errors: validation.error.issues.map((issue) => ({
          field: issue.path.join("."),
          message: issue.message,
        })),
      });

      return;
    }

    const { fullName, username, email, password, phone } =
      validation.data;

    const normalizedEmail = email.toLowerCase();
    const normalizedUsername = username.toLowerCase();
    const normalizedPhone = phone || undefined;

    const existingUser = await prisma.user.findFirst({
      where: {
        OR: [
          { email: normalizedEmail },
          { username: normalizedUsername },
          ...(normalizedPhone ? [{ phone: normalizedPhone }] : []),
        ],
      },
      select: {
        email: true,
        username: true,
        phone: true,
      },
    });

    if (existingUser) {
      const field =
        existingUser.email === normalizedEmail
          ? "email"
          : existingUser.username === normalizedUsername
            ? "username"
            : "phone";

      res.status(409).json({
        success: false,
        message: `An account with this ${field} already exists`,
      });

      return;
    }

    const passwordHash = await bcrypt.hash(password, 12);

    const user = await prisma.user.create({
      data: {
        fullName,
        username: normalizedUsername,
        email: normalizedEmail,
        phone: normalizedPhone,
        passwordHash,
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
        profileImageUrl: true,
        createdAt: true,
      },
    });

    const token = generateAuthToken({
      userId: user.id,
      email: user.email,
    });

    res.status(201).json({
      success: true,
      message: "Account registered successfully",
      data: {
        user,
        token,
      },
    });
  } catch (error) {
    if (
      error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === "P2002"
    ) {
      res.status(409).json({
        success: false,
        message: "An account with these details already exists",
      });

      return;
    }

    console.error("Registration error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred during registration",
    });
  }
});

// Log in an existing user.
router.post("/login", loginIpRateLimiter, loginIdentifierRateLimiter, async (req, res) => {
  res.setHeader("Cache-Control", "no-store");
  try {
    const validation = loginSchema.safeParse(req.body);

    if (!validation.success) {
      res.status(400).json({
        success: false,
        message: "Invalid login data",
        errors: validation.error.issues.map((issue) => ({
          field: issue.path.join("."),
          message: issue.message,
        })),
      });

      return;
    }

    const { identifier, password } = validation.data;
    const normalizedIdentifier = identifier.toLowerCase();

    const user = await prisma.user.findFirst({
      where: {
        OR: [
          { email: normalizedIdentifier },
          { username: normalizedIdentifier },
        ],
      },
    });

    if (!user) {
      res.status(401).json({
        success: false,
        message: "Invalid email/username or password",
      });

      return;
    }

    const passwordMatches = await bcrypt.compare(
      password,
      user.passwordHash,
    );

    if (!passwordMatches) {
      res.status(401).json({
        success: false,
        message: "Invalid email/username or password",
      });

      return;
    }

    const token = generateAuthToken({
      userId: user.id,
      email: user.email,
    });

    res.status(200).json({
      success: true,
      message: "Login successful",
      data: {
        user: {
          id: user.id,
          fullName: user.fullName,
          username: user.username,
          email: user.email,
          phone: user.phone,
          role: user.role,
          isEmailVerified: user.isEmailVerified,
          isPhoneVerified: user.isPhoneVerified,
          profileImageUrl: user.profileImageUrl,
          createdAt: user.createdAt,
        },
        token,
      },
    });
  } catch (error) {
    console.error("Login error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred during login",
    });
  }
});

// Get the currently authenticated user.
router.get("/me", authenticate, async (req: AuthenticatedRequest, res) => {
  res.setHeader("Cache-Control", "no-store");

  try {
    const userId = req.userId;

    if (!userId) {
      res.status(401).json({
        success: false,
        message: "Authentication is required",
      });

      return;
    }

    const user = await prisma.user.findUnique({
      where: {
        id: userId,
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
        profileImageUrl: true,
        createdAt: true,
      },
    });

    if (!user) {
      res.status(401).json({
        success: false,
        message: "User account no longer exists",
      });

      return;
    }

    res.status(200).json({
      success: true,
      message: "Authenticated user retrieved successfully",
      data: {
        user,
      },
    });
  } catch (error) {
    console.error("Get authenticated user error:", error);

    res.status(500).json({
      success: false,
      message: "Unable to retrieve authenticated user. Please try again.",
    });
  }
});

// Update the currently authenticated user's profile.
router.patch("/me", authenticate, async (req: AuthenticatedRequest, res) => {
  res.setHeader("Cache-Control", "no-store");
  try {
    const userId = req.userId;
    if (!userId) {
      res.status(401).json({ success: false, message: "Authentication is required" });
      return;
    }

    // Validate the request body.
    const body = req.body;

    if (
      !body ||
      typeof body !== "object" ||
      Array.isArray(body)
    ) {
      res.status(400).json({
        success: false,
        message: "Invalid profile data",
      });

      return;
    }

    const allowedFields = [
      "fullName",
      "username",
      "email",
      "phone",
      "currentPassword",
    ];

    const suppliedFields = Object.keys(body);

    if (
      suppliedFields.length === 0 ||
      suppliedFields.some((field) => !allowedFields.includes(field))
    ) {
      res.status(400).json({
        success: false,
        message: "Provide valid profile fields to update",
      });

      return;
    }

    if (!suppliedFields.some((field) => field !== "currentPassword")) {
      res.status(400).json({ success: false, message: "Provide valid profile fields to update" });
      return;
    }

    const currentUser = await prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, email: true, phone: true, passwordHash: true },
    });
    if (!currentUser) {
      res.status(401).json({ success: false, message: "User account no longer exists" });
      return;
    }
    const updateData: Prisma.UserUpdateInput = {};
    let emailChanged = false;

    // Validate and prepare full name.
    if (body.fullName !== undefined) {
      if (
        typeof body.fullName !== "string" ||
        body.fullName.trim().length < 2 ||
        body.fullName.trim().length > 100
      ) {
        res.status(400).json({
          success: false,
          message: "Full name must be between 2 and 100 characters",
        });

        return;
      }

      updateData.fullName = body.fullName.trim();
    }

    // Validate and prepare username.
    if (body.username !== undefined) {
      if (
        typeof body.username !== "string" ||
        !/^[a-zA-Z0-9_]{3,30}$/.test(body.username.trim())
      ) {
        res.status(400).json({
          success: false,
          message:
            "Username must be 3-30 characters and contain only letters, numbers, and underscores",
        });

        return;
      }

      updateData.username = body.username.trim().toLowerCase();
    }

    // Validate and prepare email.
    if (body.email !== undefined) {
      if (
        typeof body.email !== "string" ||
        body.email.trim().length > 191 ||
        !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(body.email.trim())
      ) {
        res.status(400).json({
          success: false,
          message: "Please provide a valid email address",
        });

        return;
      }

      const normalizedEmail = body.email.trim().toLowerCase();
      if (normalizedEmail !== currentUser.email) {
        if (typeof body.currentPassword !== "string" || body.currentPassword.length === 0) {
          res.status(400).json({
            success: false,
            message: "Current password is required to change your email address",
            code: "CURRENT_PASSWORD_REQUIRED",
          });
          return;
        }
        if (!(await bcrypt.compare(body.currentPassword, currentUser.passwordHash))) {
          res.status(403).json({
            success: false,
            message: "Current password is incorrect",
            code: "INCORRECT_CURRENT_PASSWORD",
          });
          return;
        }
        emailChanged = true;
        updateData.email = normalizedEmail;
        updateData.isEmailVerified = false;
        updateData.emailVerificationCodeHash = null;
        updateData.emailVerificationExpiresAt = null;
        updateData.emailVerificationAttempts = 0;
        updateData.emailVerificationSentAt = null;
        updateData.emailVerificationTarget = null;
        updateData.passwordResetCodeHash = null;
        updateData.passwordResetExpiresAt = null;
        updateData.passwordResetAttempts = 0;
        updateData.passwordResetTarget = null;
      }
    }

    // Validate and prepare phone number.
    if (body.phone !== undefined) {
      let normalizedPhone: string | null;
      if (body.phone === null || (typeof body.phone === "string" && body.phone.trim() === "")) {
        normalizedPhone = null;
      } else if (typeof body.phone !== "string" || !/^\+?[0-9]{7,15}$/.test(body.phone.trim())) {
        res.status(400).json({ success: false, message: "Please provide a valid phone number" });
        return;
      } else {
        normalizedPhone = body.phone.trim();
      }
      if (normalizedPhone !== currentUser.phone) {
        updateData.phone = normalizedPhone;
        updateData.isPhoneVerified = false;
        updateData.phoneVerificationSentAt = null;
      }
    }

    const userSelect = {
      id: true,
      fullName: true,
      username: true,
      email: true,
      phone: true,
      role: true,
      isEmailVerified: true,
      isPhoneVerified: true,
      profileImageUrl: true,
      createdAt: true,
    } as const;
    const updateWhere: Prisma.UserWhereUniqueInput = {
  id: userId,
  email: currentUser.email,
  AND: [
    {
      phone: {
        equals: currentUser.phone,
      },
    },
  ],
  ...(emailChanged ? { passwordHash: currentUser.passwordHash } : {}),
};
    const user = Object.keys(updateData).length === 0
      ? await prisma.user.findUnique({ where: updateWhere, select: userSelect })
      : await prisma.user.update({ where: updateWhere, data: updateData, select: userSelect });
    if (!user) {
      res.status(409).json({ success: false, message: "Account information has changed. Please refresh your profile and try again." });
      return;
    }

    // Revoke active real-time connections after a successful email change.
    if (emailChanged) {
      disconnectUserSockets(
        userId,
        "EMAIL_VERIFICATION_REQUIRED",
        "Please verify your new email address to continue.",
      );
    }

    res.status(200).json({
      success: true,
      message: "Profile updated successfully",
      data: {
        user,
      },
    });
  } catch (error) {
    if (
      error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === "P2002"
    ) {
      res.status(409).json({
        success: false,
        message:
          "This email, username, or phone number is already being used by another account",
      });

      return;
    }

    if (
      error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === "P2025"
    ) {
      res.status(409).json({
        success: false,
        message: "Account information has changed. Please refresh your profile and try again.",
      });

      return;
    }

    console.error("Profile update error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while updating the profile",
    });
  }
});

// Change the currently authenticated user's password.
router.patch(
  "/change-password",
  changePasswordIpRateLimiter,
  authenticate,
  changePasswordUserRateLimiter,
  async (req: AuthenticatedRequest, res) => {
    res.setHeader("Cache-Control", "no-store");

    try {
      const userId = req.userId;

      if (!userId) {
        res.status(401).json({
          success: false,
          message: "Authentication is required",
        });
        return;
      }

      const { currentPassword, newPassword } = req.body ?? {};

      if (
        typeof currentPassword !== "string" ||
        currentPassword.length === 0 ||
        typeof newPassword !== "string"
      ) {
        res.status(400).json({
          success: false,
          message: "Current password and new password are required",
        });
        return;
      }

      if (newPassword.length < 8) {
        res.status(400).json({
          success: false,
          message: "New password must contain at least 8 characters",
        });
        return;
      }

      // bcrypt processes at most 72 UTF-8 bytes.
      if (Buffer.byteLength(newPassword, "utf8") > 72) {
        res.status(400).json({
          success: false,
          message: "New password must not exceed 72 UTF-8 bytes",
        });
        return;
      }

      const user = await prisma.user.findUnique({
        where: { id: userId },
        select: { id: true, email: true, passwordHash: true },
      });

      if (!user) {
        res.status(401).json({
          success: false,
          message: "User account no longer exists",
        });
        return;
      }

      if (!(await bcrypt.compare(currentPassword, user.passwordHash))) {
        res.status(401).json({
          success: false,
          message: "Current password is incorrect",
        });
        return;
      }

      if (await bcrypt.compare(newPassword, user.passwordHash)) {
        res.status(400).json({
          success: false,
          message: "New password must be different from current password",
        });
        return;
      }

      const newPasswordHash = await bcrypt.hash(newPassword, 12);

      // Update only if the credentials have not changed concurrently.
      const result = await prisma.user.updateMany({
        where: {
          id: user.id,
          email: user.email,
          passwordHash: user.passwordHash,
        },
        data: {
          passwordHash: newPasswordHash,
          passwordResetCodeHash: null,
          passwordResetExpiresAt: null,
          passwordResetAttempts: 0,
          passwordResetTarget: null,
        },
      });

      if (result.count !== 1) {
        res.status(409).json({
          success: false,
          message: "Account credentials have changed. Please try again.",
        });
        return;
      }

      // End current real-time connections after changing the password.
      disconnectUserSockets(
        userId,
        "SESSION_REVOKED",
        "Your password has changed. Please reconnect.",
      );

      res.status(200).json({
        success: true,
        message: "Password changed successfully",
      });
    } catch (error) {
      console.error("Change password error:", error);

      res.status(500).json({
        success: false,
        message: "An unexpected error occurred while changing the password",
      });
    }
  },
);

// Request a password-reset code.
router.post("/forgot-password", forgotPasswordIpRateLimiter, forgotPasswordEmailRateLimiter, async (req, res) => {
  res.setHeader("Cache-Control", "no-store");
  try {
    const email =
      typeof req.body?.email === "string"
        ? req.body.email.trim().toLowerCase()
        : "";

    if (email.length > 191 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      res.status(400).json({
        success: false,
        message: "Please provide a valid email address",
      });
      return;
    }

    const result = await requestPasswordReset(email);
    res.status(200).json(result);
  } catch {
    console.error("Forgot password request failed.");
    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while requesting a password reset",
    });
  }
});

// Verify a password-reset code without consuming it.
router.post("/verify-reset-code", verifyResetIpRateLimiter, verifyResetEmailRateLimiter, async (req, res) => {
  res.setHeader("Cache-Control", "no-store");
  try {
    const email =
      typeof req.body?.email === "string"
        ? req.body.email.trim().toLowerCase()
        : "";
    const resetCode =
      typeof req.body?.resetCode === "string"
        ? req.body.resetCode.trim()
        : "";

    if (
      email.length > 191 ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      !/^[0-9]{6}$/.test(resetCode)
    ) {
      res.status(400).json({
        success: false,
        message: "A valid email and six-digit reset code are required",
      });
      return;
    }

    const result = await verifyPasswordResetCode(email, resetCode);
    if (!result.success) {
      res.status(result.statusCode).json({
        success: false,
        message: result.message,
        ...(result.remainingAttempts !== undefined
          ? { data: { remainingAttempts: result.remainingAttempts } }
          : {}),
      });
      return;
    }

    res.status(200).json(result);
  } catch {
    console.error("Reset-code verification failed.");
    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while verifying the reset code",
    });
  }
});

// Reset the password using a valid reset code.
router.post("/reset-password", resetPasswordIpRateLimiter, resetPasswordEmailRateLimiter, async (req, res) => {
  res.setHeader("Cache-Control", "no-store");
  try {
    const email =
      typeof req.body?.email === "string"
        ? req.body.email.trim().toLowerCase()
        : "";
    const resetCode =
      typeof req.body?.resetCode === "string"
        ? req.body.resetCode.trim()
        : "";
    const newPassword = req.body?.newPassword;

    if (
      email.length > 191 ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      !/^[0-9]{6}$/.test(resetCode) ||
      typeof newPassword !== "string"
    ) {
      res.status(400).json({
        success: false,
        message: "Valid email, six-digit reset code, and new password are required",
      });
      return;
    }

    const result = await resetPassword(email, resetCode, newPassword);
    if (!result.success) {
      res.status(result.statusCode).json({
        success: false,
        message: result.message,
        ...(result.remainingAttempts !== undefined
          ? { data: { remainingAttempts: result.remainingAttempts } }
          : {}),
      });
      return;
    }

    res.status(200).json(result);
  } catch {
    console.error("Password reset failed.");
    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while resetting the password",
    });
  }
});

// Request an email verification OTP.
router.post(
  "/request-email-verification",
  emailRequestIpRateLimiter,
  authenticate,
  emailRequestUserRateLimiter,
  async (req: AuthenticatedRequest, res) => {
    res.setHeader("Cache-Control", "no-store");

    try {
      // Validate the request body.
      const validation =
        requestEmailVerificationSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid email verification request",
          errors: validation.error.issues.map((issue) => ({
            field: issue.path.join("."),
            message: issue.message,
          })),
        });

        return;
      }

      // Retrieve the authenticated user's ID.
      const userId = req.userId;

      if (!userId) {
        res.status(401).json({
          success: false,
          message: "Authentication is required",
        });

        return;
      }

      // Generate, store and send the verification OTP.
      const result = await requestEmailVerification(userId);

      if (!result.success) {
        if (result.retryAfterSeconds !== undefined) {
          res.setHeader(
            "Retry-After",
            result.retryAfterSeconds.toString(),
          );
        }

        res.status(result.statusCode).json({
          success: false,
          message: result.message,
          ...(result.retryAfterSeconds !== undefined
            ? {
                data: {
                  retryAfterSeconds: result.retryAfterSeconds,
                },
              }
            : {}),
        });

        return;
      }

      res.status(200).json({
        success: true,
        message: result.message,
        data: {
          expiresInSeconds: result.expiresInSeconds,
          resendAfterSeconds: result.resendAfterSeconds,
        },
      });
    } catch {
      console.error("Email verification request failed.");

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while requesting email verification",
      });
    }
  },
);


// Verify an email verification OTP.
router.post(
  "/verify-email",
  emailVerifyIpRateLimiter,
  authenticate,
  emailVerifyUserRateLimiter,
  async (req: AuthenticatedRequest, res) => {
    res.setHeader("Cache-Control", "no-store");

    try {
      // Validate the request body.
      const validation =
        verifyEmailOtpSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid email verification data",
          errors: validation.error.issues.map((issue) => ({
            field: issue.path.join("."),
            message: issue.message,
          })),
        });

        return;
      }

      // Retrieve the authenticated user's ID.
      const userId = req.userId;

      if (!userId) {
        res.status(401).json({
          success: false,
          message: "Authentication is required",
        });

        return;
      }

      // Retrieve the submitted OTP.
      const { code } = validation.data;

      // Verify the OTP using the verification service.
      const result = await verifyEmailVerification(
        userId,
        code,
      );

      // Handle unsuccessful verification.
      if (!result.success) {
        res.status(result.statusCode).json({
          success: false,
          message: result.message,
          ...(result.remainingAttempts !== undefined
            ? {
                data: {
                  remainingAttempts:
                    result.remainingAttempts,
                },
              }
            : {}),
        });

        return;
      }

      // Return successful email verification.
      res.status(200).json({
        success: true,
        message: result.message,
        data: {
          isEmailVerified: result.isEmailVerified,
        },
      });
    } catch {
      console.error("Email OTP verification failed.");

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while verifying your email",
      });
    }
  },
);


export default router;