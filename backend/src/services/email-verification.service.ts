
import { prisma } from "../lib/prisma";

import { sendEmailVerificationCode } from "./email.service";

import {
  generateOtp,
  hashEmailOtp,
  verifyEmailOtp,
  getEmailOtpExpiry,
  EMAIL_OTP_MAX_ATTEMPTS,
  EMAIL_OTP_RESEND_COOLDOWN_MS,
} from "../utils/otp.util";

// Email verification request service response.
export type EmailVerificationRequestResult =
  | {
      success: true;
      message: string;
      expiresInSeconds: number;
      resendAfterSeconds: number;
    }
  | {
      success: false;
      statusCode: number;
      message: string;
      retryAfterSeconds?: number;
    };

// Email OTP verification service response.
export type EmailVerificationResult =
  | {
      success: true;
      message: string;
      isEmailVerified: true;
    }
  | {
      success: false;
      statusCode: number;
      message: string;
      remainingAttempts?: number;
    };

// Generate and send an email verification OTP.
export async function requestEmailVerification(
  userId: string,
): Promise<EmailVerificationRequestResult> {
  // Retrieve the authenticated user's current email.
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: {
      id: true,
      email: true,
      isEmailVerified: true,
      emailVerificationSentAt: true,
    },
  });

  // Check whether the account exists.
  if (!user) {
    return {
      success: false,
      statusCode: 404,
      message: "User account not found",
    };
  }

  // Prevent unnecessary verification requests.
  if (user.isEmailVerified) {
    return {
      success: false,
      statusCode: 409,
      message: "Your email address is already verified",
    };
  }

  const now = new Date();

  // Check the OTP resend cooldown.
  if (user.emailVerificationSentAt) {
    const elapsedMs =
      now.getTime() -
      user.emailVerificationSentAt.getTime();

    if (elapsedMs < EMAIL_OTP_RESEND_COOLDOWN_MS) {
      const retryAfterSeconds = Math.ceil(
        (EMAIL_OTP_RESEND_COOLDOWN_MS - elapsedMs) / 1000,
      );

      return {
        success: false,
        statusCode: 429,
        message: `Please wait ${retryAfterSeconds} seconds before requesting another code`,
        retryAfterSeconds,
      };
    }
  }

  // Generate a secure six-digit OTP.
  const otp = generateOtp();

  // Hash the OTP using the user's ID and email.
  const otpHash = hashEmailOtp(
    user.id,
    user.email,
    otp,
  );

  const expiresAt = getEmailOtpExpiry();

  const cooldownThreshold = new Date(
    now.getTime() - EMAIL_OTP_RESEND_COOLDOWN_MS,
  );

  // Atomically store the OTP verification details.
  const updated = await prisma.user.updateMany({
    where: {
      id: user.id,
      email: user.email,
      isEmailVerified: false,
      OR: [
        {
          emailVerificationSentAt: null,
        },
        {
          emailVerificationSentAt: {
            lte: cooldownThreshold,
          },
        },
      ],
    },
    data: {
      emailVerificationCodeHash: otpHash,
      emailVerificationExpiresAt: expiresAt,
      emailVerificationAttempts: 0,
      emailVerificationSentAt: now,
      emailVerificationTarget: user.email,
    },
  });

  // Handle concurrent requests or account changes.
  if (updated.count !== 1) {
    return {
      success: false,
      statusCode: 409,
      message:
        "Your verification state has changed. Please refresh and try again.",
    };
  }

  try {
    // Send the original OTP to the registered email.
    await sendEmailVerificationCode(
      user.email,
      otp,
    );
  } catch {
    // Invalidate only the OTP belonging to this request.
    await prisma.user.updateMany({
      where: {
        id: user.id,
        email: user.email,
        isEmailVerified: false,
        emailVerificationCodeHash: otpHash,
        emailVerificationTarget: user.email,
        emailVerificationSentAt: now,
        emailVerificationExpiresAt: expiresAt,
      },
      data: {
        emailVerificationCodeHash: null,
        emailVerificationExpiresAt: null,
        emailVerificationAttempts: 0,
        emailVerificationTarget: null,
      },
    });

    console.error("Email verification delivery failed.");

    return {
      success: false,
      statusCode: 503,
      message:
        "Unable to send the verification email. Please try again later.",
    };
  }

  return {
    success: true,
    message: "Email verification code sent successfully",
    expiresInSeconds: Math.max(
      0,
      Math.floor(
        (expiresAt.getTime() - Date.now()) / 1000,
      ),
    ),
    resendAfterSeconds: Math.max(
      0,
      Math.ceil(
        (now.getTime() +
          EMAIL_OTP_RESEND_COOLDOWN_MS -
          Date.now()) / 1000,
      ),
    ),
  };
}

// Verify the submitted email verification OTP.
export async function verifyEmailVerification(
  userId: string,
  code: string,
): Promise<EmailVerificationResult> {
  // Validate the OTP format.
  if (!/^[0-9]{6}$/.test(code)) {
    return {
      success: false,
      statusCode: 400,
      message: "Verification code must contain exactly 6 digits",
    };
  }

  // Retrieve the user's current verification details.
  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: {
      id: true,
      email: true,
      isEmailVerified: true,
      emailVerificationCodeHash: true,
      emailVerificationExpiresAt: true,
      emailVerificationAttempts: true,
      emailVerificationSentAt: true,
      emailVerificationTarget: true,
    },
  });

  // Check whether the account exists.
  if (!user) {
    return {
      success: false,
      statusCode: 404,
      message: "User account not found",
    };
  }

  // Prevent verification of an already verified email.
  if (user.isEmailVerified) {
    return {
      success: false,
      statusCode: 409,
      message: "Your email address is already verified",
    };
  }

  // Check whether the maximum attempt limit was reached.
  if (
    user.emailVerificationAttempts >=
    EMAIL_OTP_MAX_ATTEMPTS
  ) {
    return {
      success: false,
      statusCode: 429,
      message:
        "Too many incorrect attempts. Please request a new code.",
      remainingAttempts: 0,
    };
  }

  // Check whether an active verification request exists.
  if (
    !user.emailVerificationCodeHash ||
    !user.emailVerificationExpiresAt ||
    !user.emailVerificationSentAt ||
    !user.emailVerificationTarget
  ) {
    return {
      success: false,
      statusCode: 400,
      message:
        "No active verification code. Please request a new code.",
    };
  }

  // Ensure the OTP belongs to the current email address.
  if (user.emailVerificationTarget !== user.email) {
    return {
      success: false,
      statusCode: 400,
      message:
        "Your email address has changed. Please request a new code.",
    };
  }

  // Match the exact verification request during updates.
  const verificationState = {
    id: user.id,
    email: user.email,
    isEmailVerified: false,
    emailVerificationCodeHash:
      user.emailVerificationCodeHash,
    emailVerificationTarget:
      user.emailVerificationTarget,
    emailVerificationSentAt:
      user.emailVerificationSentAt,
    emailVerificationExpiresAt:
      user.emailVerificationExpiresAt,
    emailVerificationAttempts:
      user.emailVerificationAttempts,
  };

  // Check whether the OTP has expired.
  if (
    user.emailVerificationExpiresAt.getTime() <= Date.now()
  ) {
    await prisma.user.updateMany({
      where: verificationState,
      data: {
        emailVerificationCodeHash: null,
        emailVerificationExpiresAt: null,
        emailVerificationAttempts: 0,
        emailVerificationTarget: null,
      },
    });

    return {
      success: false,
      statusCode: 400,
      message:
        "Verification code has expired. Please request a new code.",
    };
  }

  // Securely compare the submitted OTP with its hash.
  const codeMatches = verifyEmailOtp(
    user.id,
    user.email,
    code,
    user.emailVerificationCodeHash,
  );

  // Ensure the verification state has not changed
  // and the OTP has not expired before updating.
  const activeVerificationState = {
    ...verificationState,
    AND: [
      {
        emailVerificationExpiresAt: {
          gt: new Date(),
        },
      },
    ],
  };

  // Handle an incorrect OTP.
  if (!codeMatches) {
    const newAttempts =
      user.emailVerificationAttempts + 1;

    const remainingAttempts = Math.max(
      0,
      EMAIL_OTP_MAX_ATTEMPTS - newAttempts,
    );

    // Atomically record the failed attempt.
    const updated = await prisma.user.updateMany({
      where: activeVerificationState,
      data:
        remainingAttempts === 0
          ? {
              emailVerificationAttempts: newAttempts,
              emailVerificationCodeHash: null,
              emailVerificationExpiresAt: null,
              emailVerificationTarget: null,
            }
          : {
              emailVerificationAttempts: newAttempts,
            },
    });

    // Reject concurrent or outdated verification requests.
    if (updated.count !== 1) {
      return {
        success: false,
        statusCode: 409,
        message:
          "Your verification state has changed. Please try again.",
      };
    }

    if (remainingAttempts === 0) {
      return {
        success: false,
        statusCode: 429,
        message:
          "Too many incorrect attempts. Please request a new code.",
        remainingAttempts: 0,
      };
    }

    return {
      success: false,
      statusCode: 400,
      message:
        `Incorrect verification code. ${remainingAttempts} attempts remaining.`,
      remainingAttempts,
    };
  }

  // Atomically verify the email and consume the OTP.
  const updated = await prisma.user.updateMany({
    where: activeVerificationState,
    data: {
      isEmailVerified: true,
      emailVerificationCodeHash: null,
      emailVerificationExpiresAt: null,
      emailVerificationAttempts: 0,
      emailVerificationSentAt: null,
      emailVerificationTarget: null,
    },
  });

  // Prevent concurrent requests from reusing the same OTP.
  if (updated.count !== 1) {
    return {
      success: false,
      statusCode: 409,
      message:
        "Your verification state has changed. Please try again.",
    };
  }

  return {
    success: true,
    message: "Email address verified successfully",
    isEmailVerified: true,
  };
}
