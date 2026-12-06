import { getIO, getUserRoom } from "./socket";

// Supported private real-time events.
type PrivateEvent =
  | "chat:conversation:changed"
  | "chat:message:new"
  | "chat:messages:read"
  | "notification:new"
  | "notification:changed"
  | "rating:changed";

// Emit an event only to the intended authenticated users.
function emitPrivateEvent(
  userIds: string[],
  event: PrivateEvent,
  payload: unknown,
): void {
  try {
    const rooms = [...new Set(userIds)]
      .filter((userId) => userId.trim().length > 0)
      .map(getUserRoom);

    if (rooms.length === 0) {
      return;
    }

    getIO().to(rooms).emit(event, payload);
  } catch (error) {
    console.error(
      `Failed to emit private event (${event}):`,
      error,
    );
  }
}

// Notify participants when a conversation changes.
export function emitConversationChanged(
  userIds: string[],
  conversationId: string,
): void {
  emitPrivateEvent(
    userIds,
    "chat:conversation:changed",
    { conversationId },
  );
}

// Deliver a newly saved message to both participants.
export function emitNewMessage(
  userIds: string[],
  conversationId: string,
  message: unknown,
): void {
  emitPrivateEvent(
    userIds,
    "chat:message:new",
    {
      conversationId,
      message,
    },
  );
}

// Synchronize message read status across devices.
export function emitMessagesRead(
  userIds: string[],
  conversationId: string,
  readerId: string,
  messageId: string,
  readAt: Date,
): void {
  emitPrivateEvent(
    userIds,
    "chat:messages:read",
    {
      conversationId,
      readerId,
      messageId,
      readAt,
    },
  );
}

// Deliver a newly created notification.
export function emitNewNotification(
  recipientId: string,
  notification: unknown,
): void {
  emitPrivateEvent(
    [recipientId],
    "notification:new",
    { notification },
  );
}

// Synchronize notification changes across devices.
export function emitNotificationChanged(
  recipientId: string,
): void {
  emitPrivateEvent(
    [recipientId],
    "notification:changed",
    {},
  );
}

// Synchronize collaborator rating changes.
export function emitRatingChanged(
  userIds: string[],
  projectId: string,
  recipientId: string,
): void {
  emitPrivateEvent(
    userIds,
    "rating:changed",
    {
      projectId,
      recipientId,
    },
  );
}