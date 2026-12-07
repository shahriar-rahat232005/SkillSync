-- AlterTable
ALTER TABLE `project` ADD COLUMN `hiddenAt` DATETIME(3) NULL,
    ADD COLUMN `isHidden` BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN `moderationReason` TEXT NULL;

-- AlterTable
ALTER TABLE `user` ADD COLUMN `isSuspended` BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN `suspendedAt` DATETIME(3) NULL,
    ADD COLUMN `suspensionReason` TEXT NULL;

-- CreateTable
CREATE TABLE `ModerationLog` (
    `id` VARCHAR(191) NOT NULL,
    `action` ENUM('SUSPEND_USER', 'RESTORE_USER', 'HIDE_PROJECT', 'RESTORE_PROJECT') NOT NULL,
    `targetId` VARCHAR(191) NOT NULL,
    `reason` TEXT NOT NULL,
    `adminId` VARCHAR(191) NOT NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    INDEX `ModerationLog_adminId_createdAt_idx`(`adminId`, `createdAt`),
    INDEX `ModerationLog_targetId_createdAt_idx`(`targetId`, `createdAt`),
    INDEX `ModerationLog_action_createdAt_idx`(`action`, `createdAt`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateIndex
CREATE INDEX `Project_isHidden_status_idx` ON `Project`(`isHidden`, `status`);

-- CreateIndex
CREATE INDEX `User_isSuspended_idx` ON `User`(`isSuspended`);

-- AddForeignKey
ALTER TABLE `ModerationLog` ADD CONSTRAINT `ModerationLog_adminId_fkey` FOREIGN KEY (`adminId`) REFERENCES `User`(`id`) ON DELETE RESTRICT ON UPDATE CASCADE;
