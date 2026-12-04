import {
  createHmac,
  randomInt,
  timingSafeEqual,
} from "node:crypto";

// Email verification OTP configuration.
export const EMAIL_OTP_EXPIRY_MS = 10 * 60 * 1000;

export const EMAIL_OTP_MAX_ATTEMPTS = 5;

export const EMAIL_OTP_RESEND_COOLDOWN_MS = 60 * 1000;

// Password-reset OTP configuration.
export const PASSWORD_RESET_OTP_EXPIRY_MS = 10 * 60 * 1000;

export const PASSWORD_RESET_OTP_MAX_ATTEMPTS = 5;

export const PASSWORD_RESET_OTP_RESEND_COOLDOWN_MS =
  60 * 1000;

// Supported OTP hashing contexts.
type OtpPurpose =
  | "email-verification"
  | "password-reset";

// Retrieve the secret used for OTP hashing.
function getOtpSecret(): Buffer {
  const secret = process.env.OTP_SECRET;

  if (!secret || !/^[a-fA-F0-9]{64}$/.test(secret)) {
    throw new Error(
      "OTP_SECRET must be a valid 64-character hexadecimal secret.",
    );
  }

  return Buffer.from(secret, "hex");
}

// Generate a cryptographically secure six-digit OTP.
export function generateOtp(): string {
  return randomInt(0, 1000000)
    .toString()
    .padStart(6, "0");
}

// Generate an HMAC hash for a specific OTP purpose.
function hashOtp(
  purpose: OtpPurpose,
  userId: string,
  email: string,
  otp: string,
): string {
  if (!/^[0-9]{6}$/.test(otp)) {
    throw new Error("Invalid OTP format.");
  }

  const normalizedEmail = email.trim().toLowerCase();

  const payload = JSON.stringify([
    purpose,
    userId,
    normalizedEmail,
    otp,
  ]);

  return createHmac("sha256", getOtpSecret())
    .update(payload)
    .digest("hex");
}

// Securely compare an OTP with its stored hash.
function verifyOtp(
  purpose: OtpPurpose,
  userId: string,
  email: string,
  otp: string,
  storedHash: string,
): boolean {
  if (!/^[0-9]{6}$/.test(otp)) {
    return false;
  }

  if (!/^[a-fA-F0-9]{64}$/.test(storedHash)) {
    return false;
  }

  const calculatedHash = hashOtp(
    purpose,
    userId,
    email,
    otp,
  );

  const calculatedBuffer = Buffer.from(
    calculatedHash,
    "hex",
  );

  const storedBuffer = Buffer.from(
    storedHash,
    "hex",
  );

  return timingSafeEqual(
    calculatedBuffer,
    storedBuffer,
  );
}

// Hash an email verification OTP.
export function hashEmailOtp(
  userId: string,
  email: string,
  otp: string,
): string {
  return hashOtp(
    "email-verification",
    userId,
    email,
    otp,
  );
}

// Verify an email verification OTP.
export function verifyEmailOtp(
  userId: string,
  email: string,
  otp: string,
  storedHash: string,
): boolean {
  return verifyOtp(
    "email-verification",
    userId,
    email,
    otp,
    storedHash,
  );
}

// Calculate the email verification OTP expiration time.
export function getEmailOtpExpiry(): Date {
  return new Date(
    Date.now() + EMAIL_OTP_EXPIRY_MS,
  );
}

// Hash a password-reset OTP.
export function hashPasswordResetOtp(
  userId: string,
  email: string,
  otp: string,
): string {
  return hashOtp(
    "password-reset",
    userId,
    email,
    otp,
  );
}

// Verify a password-reset OTP.
export function verifyPasswordResetOtp(
  userId: string,
  email: string,
  otp: string,
  storedHash: string,
): boolean {
  return verifyOtp(
    "password-reset",
    userId,
    email,
    otp,
    storedHash,
  );
}

// Calculate the password-reset OTP expiration time.
export function getPasswordResetOtpExpiry(): Date {
  return new Date(
    Date.now() + PASSWORD_RESET_OTP_EXPIRY_MS,
  );
}