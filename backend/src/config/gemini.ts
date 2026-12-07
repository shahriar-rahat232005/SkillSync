import "dotenv/config";

export const geminiConfig = {
  apiKey: process.env.GEMINI_API_KEY?.trim() ?? "",

  model:
    process.env.GEMINI_MODEL?.trim() ||
    "gemini-3.1-flash-lite",

  baseUrl:
    "https://generativelanguage.googleapis.com/v1beta",

  timeoutMs: 45000,

  maxOutputTokens: 2048,

  temperature: 0.7,
} as const;

export function isGeminiConfigured(): boolean {
  return (
    geminiConfig.apiKey.length > 0 &&
    /^[a-zA-Z0-9._-]+$/.test(geminiConfig.model)
  );
}