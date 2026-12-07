import "dotenv/config";
import nodemailer from "nodemailer";

import { sendGmailMessage } from "./gmail-api.service";

const isProduction =
  process.env.NODE_ENV === "production";

const emailTransport =
  process.env.EMAIL_TRANSPORT?.trim().toLowerCase() ||
  (isProduction ? "gmail-api" : "smtp");

if (
  emailTransport !== "smtp" &&
  emailTransport !== "gmail-api"
) {
  throw new Error("Invalid EMAIL_TRANSPORT configuration.");
}

const senderEmail =
  emailTransport === "gmail-api"
    ? process.env.GMAIL_USER?.trim()
    : process.env.SMTP_USER?.trim();

const smtpHost = process.env.SMTP_HOST;
const smtpPort = Number(process.env.SMTP_PORT || 587);
const smtpUser = process.env.SMTP_USER;
const smtpPassword = process.env.SMTP_PASSWORD;

if (
  emailTransport === "smtp" &&
  (!smtpHost || !smtpUser || !smtpPassword)
) {
  throw new Error(
    "SMTP configuration is missing. Check the SMTP variables in your .env file.",
  );
}

const smtpTransporter =
  emailTransport === "smtp"
    ? nodemailer.createTransport({
        host: smtpHost,
        port: smtpPort,
        secure: smtpPort === 465,
        auth: {
          user: smtpUser,
          pass: smtpPassword,
        },
      })
    : null;

// Generate MIME email messages without using an SMTP connection.
const mimeTransporter = nodemailer.createTransport({
  streamTransport: true,
  buffer: true,
  newline: "windows",
});

type EmailMessage = {
  to: string;
  subject: string;
  text: string;
  html: string;
};

async function deliverEmail(
  message: EmailMessage,
): Promise<void> {
  if (!senderEmail) {
    throw new Error("Email sender configuration is missing.");
  }

  const mailOptions = {
    from: `"SkillSync" <${senderEmail}>`,
    ...message,
  };

  if (emailTransport === "gmail-api") {
    const result =
      await mimeTransporter.sendMail(mailOptions);

    if (!Buffer.isBuffer(result.message)) {
      throw new Error("Unable to generate MIME email.");
    }

    await sendGmailMessage(result.message);
    return;
  }

  if (!smtpTransporter) {
    throw new Error("SMTP transporter is unavailable.");
  }

  await smtpTransporter.sendMail(mailOptions);
}

export async function sendPasswordResetEmail(
  recipientEmail: string,
  resetCode: string,
): Promise<void> {
  if (!/^[0-9]{6}$/.test(resetCode)) {
    throw new Error("Invalid password reset code format.");
  }

  await deliverEmail({
    to: recipientEmail,
    subject: "SkillSync - Password Reset Code",
    text: `Your SkillSync password reset code is ${resetCode}.

This code expires in 10 minutes.

If you did not request a password reset, please ignore this email.`,
    html: `
      <div style="font-family: Arial, sans-serif; max-width: 500px; margin: auto;">
        <h2>SkillSync Password Reset</h2>
        <p>You requested to reset your SkillSync account password.</p>
        <p>Your password reset code is:</p>
        <h1 style="letter-spacing: 6px;">${resetCode}</h1>
        <p>This code expires in <strong>10 minutes</strong>.</p>
        <p>If you did not request this, you can safely ignore this email.</p>
      </div>
    `,
  });
}

export async function sendEmailVerificationCode(
  recipientEmail: string,
  verificationCode: string,
): Promise<void> {
  if (!/^[0-9]{6}$/.test(verificationCode)) {
    throw new Error("Invalid email verification code format.");
  }

  await deliverEmail({
    to: recipientEmail,
    subject: "SkillSync - Verify Your Email Address",
    text: `Your SkillSync email verification code is ${verificationCode}.

This code expires in 10 minutes.

Do not share this code with anyone.

If you did not request this verification, please ignore this email.`,
    html: `
      <div style="font-family: Arial, sans-serif; max-width: 500px; margin: auto; color: #172033;">
        <h1 style="color: #3157D5;">SkillSync</h1>

        <h2>Verify Your Email Address</h2>

        <p>Use the following verification code to verify your SkillSync email address.</p>

        <div style="background-color: #F0F4FF; padding: 24px; border-radius: 12px; text-align: center; margin: 24px 0;">
          <span style="font-size: 36px; font-weight: bold; letter-spacing: 8px; color: #3157D5;">
            ${verificationCode}
          </span>
        </div>

        <p>This code expires in <strong>10 minutes</strong>.</p>

        <p>For your security, do not share this code with anyone.</p>

        <p>If you did not request this verification, you can safely ignore this email.</p>

        <hr style="border: none; border-top: 1px solid #E4E8F0; margin: 24px 0;">

        <p style="font-size: 12px; color: #687386;">
          SkillSync &mdash; Productive Collaboration &amp; Partner Finding Platform
        </p>
      </div>
    `,
  });
}