import { useState } from "react";

interface UserAvatarProps {
  name: string;
  imageUrl?: string | null;
  className?: string;
}

export default function UserAvatar({
  name,
  imageUrl,
  className = "h-10 w-10",
}: UserAvatarProps) {
  const [failedUrl, setFailedUrl] =
    useState<string | null>(null);

  const initials =
    name
      .trim()
      .split(/\s+/)
      .filter(Boolean)
      .slice(0, 2)
      .map((part) => part.charAt(0).toUpperCase())
      .join("") || "A";

  const showImage =
    Boolean(imageUrl) && failedUrl !== imageUrl;

  return (
    <div
      className={`flex shrink-0 items-center justify-center overflow-hidden rounded-full bg-primary/10 font-semibold text-primary ${className}`}
    >
      {showImage ? (
        <img
          src={imageUrl ?? undefined}
          alt={name}
          className="h-full w-full object-cover"
          referrerPolicy="no-referrer"
          onError={() => setFailedUrl(imageUrl ?? null)}
        />
      ) : (
        <span aria-label={name}>{initials}</span>
      )}
    </div>
  );
}