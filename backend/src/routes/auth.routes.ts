
import { Router } from "express";
import bcrypt from "bcrypt";
import { Prisma } from "../generated/prisma/client";
import { prisma } from "../lib/prisma";
import { generateAuthToken } from "../config/auth";
import {
  loginSchema,
  registerSchema,
} from "../validators/auth.validator";

const router = Router();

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


export default router;
