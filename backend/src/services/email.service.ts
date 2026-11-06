
import "dotenv/config";
import nodemailer from "nodemailer";

const smtpHost = process.env.SMTP_HOST;
const smtpPort = Number(process.env.SMTP_PORT || 587);
const smtpUser = process.env.SMTP_USER;
const smtpPassword = process.env.SMTP_PASSWORD;

if (!smtpHost || !smtpUser || !smtpPassword) {
  throw new Error(
    "SMTP configuration is missing. Check the SMTP variables in your .env file."
  );
}

const emailTransporter = nodemailer.createTransport({
  host: smtpHost,
  port: smtpPort,
  secure: smtpPort === 465,
  auth: {
    user: smtpUser,
    pass: smtpPassword,
  },
});

export async function sendPasswordResetEmail(
  recipientEmail: string,
  resetCode: string
): Promise<void> {
  await emailTransporter.sendMail({
    from: `"SkillSync" <${smtpUser}>`,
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
