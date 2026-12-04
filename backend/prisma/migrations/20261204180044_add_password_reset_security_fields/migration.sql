-- AlterTable
ALTER TABLE `user` ADD COLUMN `passwordResetSentAt` DATETIME(3) NULL,
    ADD COLUMN `passwordResetTarget` VARCHAR(191) NULL;
