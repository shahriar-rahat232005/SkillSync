
import { z } from "zod";

// Reusable username validation schema.
export const usernameSchema = z
  .string()
  .trim()
  .min(3, "Username must be at least 3 characters")
  .max(30, "Username must not exceed 30 characters")
  .regex(
    /^[a-zA-Z0-9_]+$/,
    "Username can contain only letters, numbers, and underscores",
  );

// Username availability request validation.
export const checkUsernameSchema = z.object({
  username: usernameSchema,
});

// Registration validation.
export const registerSchema = z.object({
  fullName: z
    .string()
    .trim()
    .min(2, "Full name must be at least 2 characters")
    .max(100, "Full name must not exceed 100 characters"),

  username: usernameSchema,

  email: z
    .string()
    .trim()
    .email("Please provide a valid email address")
    .max(191, "Email must not exceed 191 characters"),

  password: z
    .string()
    .min(8, "Password must be at least 8 characters")
    .max(72, "Password must not exceed 72 characters"),

  phone: z
    .string()
    .trim()
    .max(20, "Phone number must not exceed 20 characters")
    .optional()
    .or(z.literal("")),
});

export type RegisterInput = z.infer<typeof registerSchema>;

// Login validation.
export const loginSchema = z.object({
  identifier: z
    .string()
    .trim()
    .min(1, "Email or username is required"),

  password: z
    .string()
    .min(1, "Password is required"),
});

export type LoginInput = z.infer<typeof loginSchema>;

// Email verification request validation.
export const requestEmailVerificationSchema = z
  .object({})
  .strict();

// Reusable six-digit OTP validation.
export const otpSchema = z
  .string()
  .regex(
    /^[0-9]{6}$/,
    "Verification code must contain exactly 6 digits",
  );

// Email OTP verification validation.
export const verifyEmailOtpSchema = z
  .object({
    code: otpSchema,
  })
  .strict();

export type RequestEmailVerificationInput = z.infer<
  typeof requestEmailVerificationSchema
>;

export type VerifyEmailOtpInput = z.infer<
  typeof verifyEmailOtpSchema
>;
