import type { Prisma } from "../generated/prisma/client";
import { emitNewNotification } from "../sockets/chat.socket";

type NotificationInput = {
  type: Prisma.NotificationUncheckedCreateInput["type"];
  title: string;
  content: string;
  recipientId: string;
  actorId?: string;
  projectId?: string;
  conversationId?: string;
};

export async function createActivityNotification(
  tx: Prisma.TransactionClient,
  input: NotificationInput,
) {
  // Prevent self-notifications.
  if (input.recipientId === input.actorId) {
    return null;
  }

  return tx.notification.create({
    data: input,
  });
}

export function publishActivityNotification(
  notification: Awaited<
    ReturnType<typeof createActivityNotification>
  >,
): void {
  if (notification) {
    emitNewNotification(
      notification.recipientId,
      notification,
    );
  }
}