-- AlterTable
ALTER TABLE `project` ADD COLUMN `coverImagePublicId` VARCHAR(255) NULL,
    ADD COLUMN `coverImageUrl` TEXT NULL;

-- AlterTable
ALTER TABLE `user` ADD COLUMN `profileImagePublicId` VARCHAR(255) NULL,
    ADD COLUMN `profileImageUrl` TEXT NULL;

-- CreateTable
CREATE TABLE `ProjectAttachment` (
    `id` VARCHAR(191) NOT NULL,
    `fileName` VARCHAR(255) NOT NULL,
    `fileUrl` TEXT NOT NULL,
    `publicId` VARCHAR(255) NOT NULL,
    `mimeType` VARCHAR(100) NOT NULL,
    `resourceType` VARCHAR(20) NOT NULL,
    `sizeBytes` INTEGER NOT NULL,
    `projectId` VARCHAR(191) NOT NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    INDEX `ProjectAttachment_projectId_createdAt_idx`(`projectId`, `createdAt`),
    UNIQUE INDEX `ProjectAttachment_resourceType_publicId_key`(`resourceType`, `publicId`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- AddForeignKey
ALTER TABLE `ProjectAttachment` ADD CONSTRAINT `ProjectAttachment_projectId_fkey` FOREIGN KEY (`projectId`) REFERENCES `Project`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;
