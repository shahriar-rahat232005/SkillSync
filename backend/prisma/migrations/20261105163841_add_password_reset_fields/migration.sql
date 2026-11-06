-- AlterTable
ALTER TABLE `user` ADD COLUMN `passwordResetAttempts` INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN `passwordResetCodeHash` VARCHAR(255) NULL,
    ADD COLUMN `passwordResetExpiresAt` DATETIME(3) NULL;
