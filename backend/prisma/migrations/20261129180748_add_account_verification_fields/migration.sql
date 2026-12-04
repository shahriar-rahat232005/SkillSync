-- AlterTable
ALTER TABLE `user` ADD COLUMN `emailVerificationAttempts` INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN `emailVerificationCodeHash` VARCHAR(255) NULL,
    ADD COLUMN `emailVerificationExpiresAt` DATETIME(3) NULL,
    ADD COLUMN `emailVerificationSentAt` DATETIME(3) NULL,
    ADD COLUMN `emailVerificationTarget` VARCHAR(191) NULL,
    ADD COLUMN `phoneVerificationSentAt` DATETIME(3) NULL;
