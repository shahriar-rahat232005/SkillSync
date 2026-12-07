import "dotenv/config";

import { prisma } from "../lib/prisma";

async function main(): Promise<void> {
  const identifier = process.argv[2]
    ?.trim()
    .toLowerCase();

  if (!identifier) {
    console.error(
      "Usage: npx tsx src/scripts/promote-admin.ts <email-or-username>",
    );

    process.exitCode = 1;
    return;
  }

  const user = await prisma.user.findFirst({
    where: {
      OR: [
        { email: identifier },
        { username: identifier },
      ],
    },

    select: {
      id: true,
      fullName: true,
      username: true,
      email: true,
      role: true,
      isEmailVerified: true,
    },
  });

  if (!user) {
    console.error("User account not found.");

    process.exitCode = 1;
    return;
  }

  if (!user.isEmailVerified) {
    console.error(
      "The account must verify its email before becoming an administrator.",
    );

    process.exitCode = 1;
    return;
  }

  if (user.role === "ADMIN") {
    console.log(
      `${user.username} is already an administrator.`,
    );

    return;
  }

  const result = await prisma.user.updateMany({
    where: {
      id: user.id,
      email: user.email,
      isEmailVerified: true,
      role: "USER",
    },

    data: {
      role: "ADMIN",
    },
  });

  if (result.count !== 1) {
    console.error(
      "Account information changed. Please try again.",
    );

    process.exitCode = 1;
    return;
  }

  console.log(
    "Administrator account configured successfully.",
  );

  console.log(`Username: ${user.username}`);
  console.log(`Full name: ${user.fullName}`);
  console.log("Role: ADMIN");
}

main()
  .catch((error) => {
    console.error(
      "Administrator setup failed:",
      error,
    );

    process.exitCode = 1;
  })
  .finally(async () => {
    await prisma.$disconnect();
  });