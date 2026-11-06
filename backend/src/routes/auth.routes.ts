
import { Router } from "express";
import { createHash, randomInt, timingSafeEqual } from "node:crypto";
import bcrypt from "bcrypt";
import { Prisma } from "../generated/prisma/client";
import { prisma } from "../lib/prisma";
import {
  generateAuthToken,
  verifyAuthToken,
} from "../config/auth";
import {
  loginSchema,
  registerSchema,
} from "../validators/auth.validator";
import { sendPasswordResetEmail } from "../services/email.service";

const router = Router();

// Register a new user.
router.post("/register", async (req, res) => {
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
router.post("/login", async (req, res) => {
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
router.get("/me", async (req, res) => {
  try {
    const authHeader = req.headers.authorization;

    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      res.status(401).json({
        success: false,
        message: "Authentication token is required",
      });
      return;
    }

    const token = authHeader.substring(7);
    const payload = verifyAuthToken(token);

    const user = await prisma.user.findUnique({
      where: {
        id: payload.userId,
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
    res.status(401).json({
      success: false,
      message: "Invalid or expired authentication token",
    });
  }
});

// Update the currently authenticated user's profile.
router.patch("/me", async (req, res) => {
  try {
    // Verify authentication.
    const authHeader = req.headers.authorization;

    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      res.status(401).json({
        success: false,
        message: "Authentication token is required",
      });
      return;
    }

    const token = authHeader.substring(7);
    const payload = verifyAuthToken(token);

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

    const updateData: Prisma.UserUpdateInput = {};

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
        !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(body.email.trim())
      ) {
        res.status(400).json({
          success: false,
          message: "Please provide a valid email address",
        });
        return;
      }

      updateData.email = body.email.trim().toLowerCase();

      // Require email verification again after changing email.
      updateData.isEmailVerified = false;
    }

    // Validate and prepare phone number.
    if (body.phone !== undefined) {
      if (body.phone === null || body.phone === "") {
        updateData.phone = null;
        updateData.isPhoneVerified = false;
      } else if (
        typeof body.phone !== "string" ||
        !/^\+?[0-9]{7,15}$/.test(body.phone.trim())
      ) {
        res.status(400).json({
          success: false,
          message: "Please provide a valid phone number",
        });
        return;
      } else {
        updateData.phone = body.phone.trim();
        updateData.isPhoneVerified = false;
      }
    }

    // Update only the authenticated user's record.
    const user = await prisma.user.update({
      where: {
        id: payload.userId,
      },
      data: updateData,
      select: {
        id: true,
        fullName: true,
        username: true,
        email: true,
        phone: true,
        role: true,
        isEmailVerified: true,
        isPhoneVerified: true,
        createdAt: true,
      },
    });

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
      res.status(404).json({
        success: false,
        message: "User account not found",
      });
      return;
    }

    // Invalid or expired JWT.
    if (error instanceof Error) {
      try {
        // verifyAuthToken throws when the token is invalid.
        // The update operation is not reached in that case.
        if (
          error.name === "JsonWebTokenError" ||
          error.name === "TokenExpiredError" ||
          error.name === "NotBeforeError"
        ) {
          res.status(401).json({
            success: false,
            message: "Invalid or expired authentication token",
          });
          return;
        }
      } catch {
        // Continue to the general error response.
      }
    }

    console.error("Profile update error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while updating the profile",
    });
  }
});


// Change the currently authenticated user's password.
router.patch("/change-password", async (req, res) => {
  try {
    // Verify authentication.
    const authHeader = req.headers.authorization;

    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      res.status(401).json({
        success: false,
        message: "Authentication token is required",
      });
      return;
    }

    const token = authHeader.substring(7);
    const payload = verifyAuthToken(token);

    // Validate request body.
    const { currentPassword, newPassword } = req.body ?? {};

    if (
      typeof currentPassword !== "string" ||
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

    if (newPassword.length > 72) {
      res.status(400).json({
        success: false,
        message: "New password cannot exceed 72 characters",
      });
      return;
    }

    if (currentPassword === newPassword) {
      res.status(400).json({
        success: false,
        message: "New password must be different from current password",
      });
      return;
    }

    // Find the authenticated user.
    const user = await prisma.user.findUnique({
      where: {
        id: payload.userId,
      },
      select: {
        id: true,
        passwordHash: true,
      },
    });

    if (!user) {
      res.status(404).json({
        success: false,
        message: "User account not found",
      });
      return;
    }

    // Verify the current password.
    const passwordMatches = await bcrypt.compare(
      currentPassword,
      user.passwordHash,
    );

    if (!passwordMatches) {
      res.status(401).json({
        success: false,
        message: "Current password is incorrect",
      });
      return;
    }

    // Hash the new password.
    const newPasswordHash = await bcrypt.hash(newPassword, 12);

    // Save the new password hash in MySQL.
    await prisma.user.update({
      where: {
        id: user.id,
      },
      data: {
        passwordHash: newPasswordHash,
      },
    });

    res.status(200).json({
      success: true,
      message: "Password changed successfully",
    });
  } catch (error) {
    if (
      error instanceof Error &&
      (
        error.name === "JsonWebTokenError" ||
        error.name === "TokenExpiredError" ||
        error.name === "NotBeforeError"
      )
    ) {
      res.status(401).json({
        success: false,
        message: "Invalid or expired authentication token",
      });
      return;
    }

    console.error("Change password error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while changing the password",
    });
  }
});

// Request a password-reset code.
router.post("/forgot-password", async (req, res) => {
  try {
    const email =
      typeof req.body?.email === "string"
        ? req.body.email.trim().toLowerCase()
        : "";

    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      res.status(400).json({
        success: false,
        message: "Please provide a valid email address",
      });
      return;
    }

    const user = await prisma.user.findUnique({
      where: { email },
      select: { id: true },
    });

    // Use the same response whether the account exists or not.
    const message =
      "If an account exists with this email, a password-reset code will be sent.";

    if (!user) {
      res.status(200).json({
        success: true,
        message,
      });
      return;
    }

    // Generate a six-digit reset code.
    const resetCode = randomInt(100000, 1000000).toString();

    // Store only the SHA-256 hash of the code.
    const resetCodeHash = createHash("sha256")
      .update(resetCode)
      .digest("hex");

    // Save the code hash and its 10-minute expiry.
    await prisma.user.update({
      where: { id: user.id },
      data: {
        passwordResetCodeHash: resetCodeHash,
        passwordResetExpiresAt: new Date(Date.now() + 10 * 60 * 1000),
        passwordResetAttempts: 0,
      },
    });

    try {
      await sendPasswordResetEmail(email, resetCode);
    } catch (emailError) {
      // Clear the reset code if the email could not be sent.
      await prisma.user.update({
        where: { id: user.id },
        data: {
          passwordResetCodeHash: null,
          passwordResetExpiresAt: null,
          passwordResetAttempts: 0,
        },
      });

      console.error("Password-reset email error:", emailError);

      res.status(500).json({
        success: false,
        message: "Unable to send the password-reset email. Please try again later.",
      });
      return;
    }

    res.status(200).json({
      success: true,
      message,
    });
  } catch (error) {
    console.error("Forgot password error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while requesting a password reset",
    });
  }
});

// Verify a password-reset code.
router.post("/verify-reset-code", async (req, res) => {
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
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      !/^\d{6}$/.test(resetCode)
    ) {
      res.status(400).json({
        success: false,
        message: "A valid email and six-digit reset code are required",
      });
      return;
    }

    const user = await prisma.user.findUnique({
      where: { email },
      select: {
        id: true,
        passwordResetCodeHash: true,
        passwordResetExpiresAt: true,
        passwordResetAttempts: true,
      },
    });

    if (
      !user ||
      !user.passwordResetCodeHash ||
      !user.passwordResetExpiresAt
    ) {
      res.status(400).json({
        success: false,
        message: "Invalid or expired reset code",
      });
      return;
    }

    if (user.passwordResetExpiresAt.getTime() <= Date.now()) {
      await prisma.user.update({
        where: { id: user.id },
        data: {
          passwordResetCodeHash: null,
          passwordResetExpiresAt: null,
          passwordResetAttempts: 0,
        },
      });

      res.status(400).json({
        success: false,
        message: "Reset code has expired. Please request a new one.",
      });
      return;
    }

    if (user.passwordResetAttempts >= 5) {
      res.status(400).json({
        success: false,
        message: "Too many incorrect attempts. Please request a new code.",
      });
      return;
    }

    const submittedHash = createHash("sha256")
      .update(resetCode)
      .digest("hex");

    const storedHash = Buffer.from(user.passwordResetCodeHash, "hex");
    const submittedHashBuffer = Buffer.from(submittedHash, "hex");

    const codeMatches =
      storedHash.length === submittedHashBuffer.length &&
      timingSafeEqual(storedHash, submittedHashBuffer);

    if (!codeMatches) {
      const newAttempts = user.passwordResetAttempts + 1;

      await prisma.user.update({
        where: { id: user.id },
        data:
          newAttempts >= 5
            ? {
                passwordResetCodeHash: null,
                passwordResetExpiresAt: null,
                passwordResetAttempts: 0,
              }
            : {
                passwordResetAttempts: newAttempts,
              },
      });

      res.status(400).json({
        success: false,
        message:
          newAttempts >= 5
            ? "Too many incorrect attempts. Please request a new code."
            : `Incorrect reset code. ${5 - newAttempts} attempts remaining.`,
      });
      return;
    }

    res.status(200).json({
      success: true,
      message: "Reset code verified successfully",
    });
  } catch (error) {
    console.error("Reset-code verification error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while verifying the reset code",
    });
  }
});

// Reset the password using a valid reset code.
router.post("/reset-password", async (req, res) => {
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
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      !/^\d{6}$/.test(resetCode) ||
      typeof newPassword !== "string"
    ) {
      res.status(400).json({
        success: false,
        message: "Valid email, six-digit reset code, and new password are required",
      });
      return;
    }

    if (newPassword.length < 8 || newPassword.length > 72) {
      res.status(400).json({
        success: false,
        message: "Password must contain between 8 and 72 characters",
      });
      return;
    }

    const user = await prisma.user.findUnique({
      where: { email },
      select: {
        id: true,
        passwordResetCodeHash: true,
        passwordResetExpiresAt: true,
        passwordResetAttempts: true,
      },
    });

    if (
      !user ||
      !user.passwordResetCodeHash ||
      !user.passwordResetExpiresAt
    ) {
      res.status(400).json({
        success: false,
        message: "Invalid or expired reset code",
      });
      return;
    }

    if (user.passwordResetExpiresAt.getTime() <= Date.now()) {
      await prisma.user.update({
        where: { id: user.id },
        data: {
          passwordResetCodeHash: null,
          passwordResetExpiresAt: null,
          passwordResetAttempts: 0,
        },
      });

      res.status(400).json({
        success: false,
        message: "Reset code has expired. Please request a new one.",
      });
      return;
    }

    if (user.passwordResetAttempts >= 5) {
      res.status(400).json({
        success: false,
        message: "Too many incorrect attempts. Please request a new code.",
      });
      return;
    }

    const submittedHash = createHash("sha256")
      .update(resetCode)
      .digest("hex");

    const storedHash = Buffer.from(user.passwordResetCodeHash, "hex");
    const submittedHashBuffer = Buffer.from(submittedHash, "hex");

    const codeMatches =
      storedHash.length === submittedHashBuffer.length &&
      timingSafeEqual(storedHash, submittedHashBuffer);

    if (!codeMatches) {
      const newAttempts = user.passwordResetAttempts + 1;

      await prisma.user.update({
        where: { id: user.id },
        data:
          newAttempts >= 5
            ? {
                passwordResetCodeHash: null,
                passwordResetExpiresAt: null,
                passwordResetAttempts: 0,
              }
            : {
                passwordResetAttempts: newAttempts,
              },
      });

      res.status(400).json({
        success: false,
        message:
          newAttempts >= 5
            ? "Too many incorrect attempts. Please request a new code."
            : `Incorrect reset code. ${5 - newAttempts} attempts remaining.`,
      });
      return;
    }

    // Hash the new password.
    const newPasswordHash = await bcrypt.hash(newPassword, 12);

    // Update the password and invalidate the reset code.
    await prisma.user.update({
      where: { id: user.id },
      data: {
        passwordHash: newPasswordHash,
        passwordResetCodeHash: null,
        passwordResetExpiresAt: null,
        passwordResetAttempts: 0,
      },
    });

    res.status(200).json({
      success: true,
      message: "Password reset successfully. You can now log in.",
    });
  } catch (error) {
    console.error("Password reset error:", error);

    res.status(500).json({
      success: false,
      message: "An unexpected error occurred while resetting the password",
    });
  }
});

export default router;
