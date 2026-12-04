import bcrypt from "bcrypt";

import { prisma } from "../lib/prisma";

import { sendPasswordResetEmail } from "./email.service";

import { disconnectUserSockets } from "../sockets/socket";

import {
  generateOtp,
  hashPasswordResetOtp,
  verifyPasswordResetOtp,
  getPasswordResetOtpExpiry,
  PASSWORD_RESET_OTP_MAX_ATTEMPTS,
  PASSWORD_RESET_OTP_RESEND_COOLDOWN_MS,
} from "../utils/otp.util";

// Generic response to prevent direct account enumeration.
const RESET_REQUEST_MESSAGE =
  "If an account exists with this email, a password-reset code will be sent.";

// Password-reset service failure response.
type PasswordResetFailure = {
  success: false;
  statusCode: number;
  message: string;
  remainingAttempts?: number;
};

// Password-reset request response.
export type PasswordResetRequestResult = {
  success: true;
  message: string;
};

// Password-reset code verification response.
export type PasswordResetVerificationResult =
  | {
      success: true;
      message: string;
    }
  | PasswordResetFailure;

// Password-reset completion response.
export type PasswordResetResult =
  | {
      success: true;
      message: string;
    }
  | PasswordResetFailure;

// Normalize an email address.
function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

// Return a generic invalid-code response.
function invalidCode(): PasswordResetFailure {
  return {
    success: false,
    statusCode: 400,
    message:
      "Invalid or expired reset code. Please request a new code.",
  };
}

// Return a response for concurrent account changes.
function stateChanged(): PasswordResetFailure {
  return {
    success: false,
    statusCode: 409,
    message:
      "Your password-reset state has changed. Please try again.",
  };
}

// Generate and send a password-reset OTP.
export async function requestPasswordReset(
  email: string,
): Promise<PasswordResetRequestResult> {
  const normalizedEmail = normalizeEmail(email);

  const response: PasswordResetRequestResult = {
    success: true,
    message: RESET_REQUEST_MESSAGE,
  };

  const user = await prisma.user.findUnique({
    where: {
      email: normalizedEmail,
    },
    select: {
      id: true,
      email: true,
      passwordHash: true,
      passwordResetSentAt: true,
    },
  });

  // Do not reveal whether an account exists.
  if (!user) {
    return response;
  }

  const now = new Date();

  // Enforce the resend cooldown.
  if (user.passwordResetSentAt) {
    const elapsedMs =
      now.getTime() -
      user.passwordResetSentAt.getTime();

    if (
      elapsedMs <
      PASSWORD_RESET_OTP_RESEND_COOLDOWN_MS
    ) {
      return response;
    }
  }

  const otp = generateOtp();

  const otpHash = hashPasswordResetOtp(
    user.id,
    user.email,
    otp,
  );

  const expiresAt = getPasswordResetOtpExpiry();

  const cooldownThreshold = new Date(
    now.getTime() -
      PASSWORD_RESET_OTP_RESEND_COOLDOWN_MS,
  );

  // Atomically reserve a new password-reset request.
  const updated = await prisma.user.updateMany({
    where: {
      id: user.id,
      email: user.email,
      passwordHash: user.passwordHash,
      OR: [
        {
          passwordResetSentAt: null,
        },
        {
          passwordResetSentAt: {
            lte: cooldownThreshold,
          },
        },
      ],
    },
    data: {
      passwordResetCodeHash: otpHash,
      passwordResetExpiresAt: expiresAt,
      passwordResetAttempts: 0,
      passwordResetSentAt: now,
      passwordResetTarget: user.email,
    },
  });

  // Another request or credential change may have won.
  if (updated.count !== 1) {
    return response;
  }

  try {
    await sendPasswordResetEmail(
      user.email,
      otp,
    );
  } catch {
    // Invalidate only the OTP belonging to this request.
    await prisma.user.updateMany({
      where: {
        id: user.id,
        email: user.email,
        passwordHash: user.passwordHash,
        passwordResetCodeHash: otpHash,
        passwordResetExpiresAt: expiresAt,
        passwordResetSentAt: now,
        passwordResetTarget: user.email,
      },
      data: {
        passwordResetCodeHash: null,
        passwordResetExpiresAt: null,
        passwordResetAttempts: 0,
        passwordResetTarget: null,
      },
    });

    // Retain the resend timestamp to enforce cooldown.
    console.error("Password-reset email delivery failed.");
  }

  // Return the same response for missing accounts,
  // cooldown restrictions and email-delivery failures.
  return response;
}

// Retrieve the current password-reset state.
async function getPasswordResetUser(
  email: string,
) {
  return prisma.user.findUnique({
    where: {
      email: normalizeEmail(email),
    },
    select: {
      id: true,
      email: true,
      passwordHash: true,
      passwordResetCodeHash: true,
      passwordResetExpiresAt: true,
      passwordResetAttempts: true,
      passwordResetSentAt: true,
      passwordResetTarget: true,
    },
  });
}

type PasswordResetUser = NonNullable<
  Awaited<ReturnType<typeof getPasswordResetUser>>
>;

// Match the exact password-reset request.
function getResetState(user: PasswordResetUser) {
  return {
    id: user.id,
    email: user.email,
    passwordHash: user.passwordHash,
    passwordResetCodeHash:
      user.passwordResetCodeHash,
    passwordResetExpiresAt:
      user.passwordResetExpiresAt,
    passwordResetAttempts:
      user.passwordResetAttempts,
    passwordResetSentAt:
      user.passwordResetSentAt,
    passwordResetTarget:
      user.passwordResetTarget,
  };
}

// Match an active, unexpired password-reset request.
function getActiveResetState(
  user: PasswordResetUser,
) {
  return {
    ...getResetState(user),
    AND: [
      {
        passwordResetExpiresAt: {
          gt: new Date(),
        },
      },
    ],
  };
}

// Validate a submitted password-reset OTP.
async function validatePasswordResetCode(
  email: string,
  code: string,
): Promise<
  | {
      success: true;
      user: PasswordResetUser;
    }
  | PasswordResetFailure
> {
  // Validate the six-digit OTP format.
  if (!/^[0-9]{6}$/.test(code)) {
    return {
      success: false,
      statusCode: 400,
      message:
        "Reset code must contain exactly 6 digits",
    };
  }

  const user = await getPasswordResetUser(email);

  if (!user) {
    return invalidCode();
  }

  // Enforce the maximum number of incorrect attempts.
  if (
    user.passwordResetAttempts >=
    PASSWORD_RESET_OTP_MAX_ATTEMPTS
  ) {
    return invalidCode();
  }

  // Ensure an active password-reset request exists.
  if (
    !user.passwordResetCodeHash ||
    !user.passwordResetExpiresAt ||
    !user.passwordResetSentAt ||
    !user.passwordResetTarget
  ) {
    return invalidCode();
  }

  // Ensure the reset request belongs to the current email.
  if (
    user.passwordResetTarget !== user.email
  ) {
    return invalidCode();
  }

  // Check OTP expiration.
  if (
    user.passwordResetExpiresAt.getTime() <=
    Date.now()
  ) {
    await prisma.user.updateMany({
      where: getResetState(user),
      data: {
        passwordResetCodeHash: null,
        passwordResetExpiresAt: null,
        passwordResetAttempts: 0,
        passwordResetTarget: null,
      },
    });

    return invalidCode();
  }

  // Securely compare the submitted OTP.
  const codeMatches = verifyPasswordResetOtp(
    user.id,
    user.email,
    code,
    user.passwordResetCodeHash,
  );

  if (!codeMatches) {
    const newAttempts =
      user.passwordResetAttempts + 1;

    const remainingAttempts = Math.max(
      0,
      PASSWORD_RESET_OTP_MAX_ATTEMPTS -
        newAttempts,
    );

    // Atomically record the incorrect attempt.
    const updated = await prisma.user.updateMany({
      where: getActiveResetState(user),
      data:
        remainingAttempts === 0
          ? {
              passwordResetAttempts:
                newAttempts,
              passwordResetCodeHash: null,
              passwordResetExpiresAt: null,
              passwordResetTarget: null,
            }
          : {
              passwordResetAttempts:
                newAttempts,
            },
    });

    // Reject outdated or concurrent requests.
    if (updated.count !== 1) {
      return stateChanged();
    }

    // Invalidate the OTP after five incorrect attempts.
    if (remainingAttempts === 0) {
      return {
        success: false,
        statusCode: 400,
        message:
          "Too many incorrect attempts. Please request a new code.",
        remainingAttempts: 0,
      };
    }

    return {
      success: false,
      statusCode: 400,
      message:
        `Incorrect reset code. ${remainingAttempts} attempts remaining.`,
      remainingAttempts,
    };
  }

  // Recheck that the validated OTP is still active.
  const activeUser = await prisma.user.findFirst({
    where: getActiveResetState(user),
    select: {
      id: true,
    },
  });

  if (!activeUser) {
    return stateChanged();
  }

  return {
    success: true,
    user,
  };
}

// Verify a reset code without consuming it.
export async function verifyPasswordResetCode(
  email: string,
  code: string,
): Promise<PasswordResetVerificationResult> {
  const result =
    await validatePasswordResetCode(
      email,
      code,
    );

  if (!result.success) {
    return result;
  }

  return {
    success: true,
    message: "Reset code verified successfully",
  };
}

// Reset the password and consume the OTP.
export async function resetPassword(
  email: string,
  code: string,
  newPassword: string,
): Promise<PasswordResetResult> {
  // Validate the new password.
  if (
    typeof newPassword !== "string" ||
    newPassword.length < 8
  ) {
    return {
      success: false,
      statusCode: 400,
      message:
        "New password must contain at least 8 characters",
    };
  }

  // bcrypt supports a maximum of 72 password bytes.
  if (
    Buffer.byteLength(newPassword, "utf8") > 72
  ) {
    return {
      success: false,
      statusCode: 400,
      message:
        "New password must not exceed 72 UTF-8 bytes",
    };
  }

  // Revalidate the OTP before resetting the password.
  const result =
    await validatePasswordResetCode(
      email,
      code,
    );

  if (!result.success) {
    return result;
  }

  const user = result.user;

  // Hash the new password.
  const newPasswordHash = await bcrypt.hash(
    newPassword,
    12,
  );

  // Atomically change the password and consume the OTP.
  // Recheck expiration after password hashing.
  const updated = await prisma.user.updateMany({
    where: getActiveResetState(user),
    data: {
      passwordHash: newPasswordHash,
      passwordResetCodeHash: null,
      passwordResetExpiresAt: null,
      passwordResetAttempts: 0,
      passwordResetTarget: null,
    },
  });

  // Prevent concurrent requests from reusing the OTP.
  if (updated.count !== 1) {
    return stateChanged();
  }

  // Disconnect active real-time connections.
  try {
    disconnectUserSockets(
      user.id,
      "SESSION_REVOKED",
      "Your password has been reset. Please reconnect.",
    );
  } catch {
    // The password has already been changed successfully.
    console.error(
      "Unable to disconnect user sockets after password reset.",
    );
  }

  return {
    success: true,
    message:
      "Password reset successfully. You can now log in.",
  };
}