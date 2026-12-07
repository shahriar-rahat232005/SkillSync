import "dotenv/config";

let cachedAccessToken: string | null = null;
let accessTokenExpiresAt = 0;

let refreshInProgress: Promise<string> | null = null;

function requiredVariable(name: string): string {
  const value = process.env[name]?.trim();

  if (!value) {
    throw new Error(
      `Required Gmail environment variable ${name} is missing.`,
    );
  }

  return value;
}

async function refreshAccessToken(): Promise<string> {
  const body = new URLSearchParams({
    client_id: requiredVariable("GMAIL_CLIENT_ID"),
    client_secret: requiredVariable("GMAIL_CLIENT_SECRET"),
    refresh_token: requiredVariable("GMAIL_REFRESH_TOKEN"),
    grant_type: "refresh_token",
  });

  const response = await fetch(
    "https://oauth2.googleapis.com/token",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body,
      signal: AbortSignal.timeout(15000),
    },
  );

  if (!response.ok) {
    throw new Error(
      `Gmail OAuth token refresh failed (HTTP ${response.status}).`,
    );
  }

  const result = (await response.json()) as {
    access_token?: string;
    expires_in?: number;
  };

  if (
    typeof result.access_token !== "string" ||
    !result.access_token ||
    typeof result.expires_in !== "number" ||
    !Number.isFinite(result.expires_in) ||
    result.expires_in <= 0
  ) {
    throw new Error("Invalid Gmail OAuth token response.");
  }

  cachedAccessToken = result.access_token;

  accessTokenExpiresAt =
    Date.now() + result.expires_in * 1000;

  return cachedAccessToken;
}

async function getAccessToken(): Promise<string> {
  if (
    cachedAccessToken &&
    Date.now() < accessTokenExpiresAt - 60000
  ) {
    return cachedAccessToken;
  }

  if (!refreshInProgress) {
    refreshInProgress = refreshAccessToken().finally(() => {
      refreshInProgress = null;
    });
  }

  return refreshInProgress;
}

async function sendRequest(
  raw: string,
  accessToken: string,
): Promise<Response> {
  return fetch(
    "https://gmail.googleapis.com/gmail/v1/users/me/messages/send",
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ raw }),
      signal: AbortSignal.timeout(20000),
    },
  );
}

export async function sendGmailMessage(
  message: Buffer,
): Promise<void> {
  const raw = message.toString("base64url");

  let token = await getAccessToken();
  let response = await sendRequest(raw, token);

  // Retry once if Google rejects an expired access token.
  if (response.status === 401) {
    if (cachedAccessToken === token) {
      cachedAccessToken = null;
      accessTokenExpiresAt = 0;
    }

    token = await getAccessToken();
    response = await sendRequest(raw, token);
  }

  if (!response.ok) {
    throw new Error(
      `Gmail API email delivery failed (HTTP ${response.status}).`,
    );
  }
}