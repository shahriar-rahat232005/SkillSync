import type {
  Prisma,
} from "../generated/prisma/client";

import { prisma } from "../lib/prisma";

type BlockingDatabase = Pick<
  Prisma.TransactionClient,
  "userBlock"
>;

// Retrieve the blocking relationship in both directions.
export async function getBlockingRelationship(
  firstUserId: string,
  secondUserId: string,
  db: BlockingDatabase = prisma,
) {
  if (firstUserId === secondUserId) {
    return {
      isBlocked: false,
      blockedByMe: false,
      blockedMe: false,
    };
  }

  const blocks = await db.userBlock.findMany({
    where: {
      OR: [
        {
          blockerId: firstUserId,
          blockedUserId: secondUserId,
        },
        {
          blockerId: secondUserId,
          blockedUserId: firstUserId,
        },
      ],
    },

    select: {
      blockerId: true,
      blockedUserId: true,
    },
  });

  const blockedByMe = blocks.some(
    (block) =>
      block.blockerId === firstUserId &&
      block.blockedUserId === secondUserId,
  );

  const blockedMe = blocks.some(
    (block) =>
      block.blockerId === secondUserId &&
      block.blockedUserId === firstUserId,
  );

  return {
    isBlocked: blockedByMe || blockedMe,
    blockedByMe,
    blockedMe,
  };
}

// Check whether either participant has blocked the other.
export async function isInteractionBlocked(
  firstUserId: string,
  secondUserId: string,
  db: BlockingDatabase = prisma,
): Promise<boolean> {
  const relationship =
    await getBlockingRelationship(
      firstUserId,
      secondUserId,
      db,
    );

  return relationship.isBlocked;
}

// Retrieve IDs of users involved in a blocking relationship.
export async function getBlockedInteractionUserIds(
  userId: string,
  db: BlockingDatabase = prisma,
): Promise<string[]> {
  const blocks = await db.userBlock.findMany({
    where: {
      OR: [
        { blockerId: userId },
        { blockedUserId: userId },
      ],
    },

    select: {
      blockerId: true,
      blockedUserId: true,
    },
  });

  return [
    ...new Set(
      blocks.map((block) =>
        block.blockerId === userId
          ? block.blockedUserId
          : block.blockerId,
      ),
    ),
  ];
}

// Lock both user rows in a consistent order.
// Blocking and message creation must use the same
// locking strategy to prevent concurrent bypasses.
export async function lockInteractionUsers(
  tx: Prisma.TransactionClient,
  firstUserId: string,
  secondUserId: string,
): Promise<boolean> {
  const userIds = [
    ...new Set([
      firstUserId,
      secondUserId,
    ]),
  ].sort();

  for (const userId of userIds) {
    const rows = await tx.$queryRaw<
      Array<{ id: string }>
    >`
      SELECT id
      FROM User
      WHERE id = ${userId}
      FOR UPDATE
    `;

    if (rows.length !== 1) {
      return false;
    }
  }

  return true;
}