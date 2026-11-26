// POST /functions/v1/explain_flags
// body: { flags: [{code, severity, reason_en, reason_hi}], language: "hi"|"en" }
// returns: { text, model }  -- the AI only explains rule-based flags; it never creates one.
import { DISCLAIMER_EN, DISCLAIMER_HI, FLAG_EXPLAIN_PROMPT, withLanguage } from "../_shared/prompts.ts";
import { audit, cors, generate, json, model } from "../_shared/gemini.ts";
import { findAccusations } from "../_shared/safety.ts";

const CODES = new Set(["DELAYED", "RETENDER_RISK_COST", "REPEAT_CONTRACTOR", "SINGLE_BID",
  "COST_ESCALATION", "DEBARRED_CONTRACTOR", "SPLIT_WORK", "NO_DATA"]);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "invalid JSON" }, 400); }
  const lang = body.language === "en" ? "en" : "hi";
  const flags = (Array.isArray(body.flags) ? body.flags : [])
    .filter((f: any) => CODES.has(f?.code))
    .map((f: any) => ({ code: f.code, severity: f.severity, reason_en: f.reason_en, reason_hi: f.reason_hi }));
  if (!flags.length) return json({ text: "", model: null });
  const input = JSON.stringify({ FLAGS_JSON: flags });
  const system = withLanguage(FLAG_EXPLAIN_PROMPT, lang);
  const m = model("flash");
  try {
    let text = await generate(system, input, m);
    if (findAccusations(text).length) {
      // fall back to the rule engine's own reasons
      text = flags.map((f: any) => (lang === "en" ? f.reason_en : f.reason_hi)).join("\n");
    }
    const disc = lang === "en" ? DISCLAIMER_EN : DISCLAIMER_HI;
    if (!text.includes(disc) && !text.includes(DISCLAIMER_EN)) text = `${text}\n${disc}`;
    await audit("explain_flags", m, system, input, text);
    return json({ text, model: m });
  } catch (e) {
    return json({ error: String(e) }, 502);
  }
});
