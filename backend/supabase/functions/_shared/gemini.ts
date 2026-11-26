// Server-side Gemini call. The API key lives ONLY in the function's environment
// (supabase secrets set GEMINI_API_KEY=...). It is never sent to, or stored in, the app.
import { createClient } from "jsr:@supabase/supabase-js@2";

const GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models";

export function model(kind: "flash" | "pro" = "flash"): string {
  return kind === "pro"
    ? (Deno.env.get("GEMINI_MODEL_PRO") ?? "gemini-2.5-pro")
    : (Deno.env.get("GEMINI_MODEL") ?? "gemini-2.5-flash");
}

export async function generate(systemPrompt: string, userText: string, modelName: string): Promise<string> {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) throw new Error("GEMINI_API_KEY is not configured on the server");
  const res = await fetch(`${GEMINI_URL}/${modelName}:generateContent`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": key },
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: systemPrompt }] },
      contents: [{ role: "user", parts: [{ text: userText }] }],
      generationConfig: { temperature: 0.2, maxOutputTokens: 2048 },
    }),
  });
  if (!res.ok) throw new Error(`Gemini HTTP ${res.status}: ${(await res.text()).slice(0, 300)}`);
  const data = await res.json();
  return (data?.candidates?.[0]?.content?.parts ?? []).map((p: { text?: string }) => p.text ?? "").join("").trim();
}

export async function sha256(text: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// Spec 8.3: log prompt, input hash and output for audit.
export async function audit(fn: string, modelName: string, prompt: string, input: string, output: string) {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return;
  const sb = createClient(url, key);
  await sb.from("ai_audit_log").insert({ function: fn, model: modelName, prompt, input_hash: await sha256(input), output });
}

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}
