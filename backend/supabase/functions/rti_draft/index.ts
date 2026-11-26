// POST /functions/v1/rti_draft
// body: { work: WORK_JSON, questions: string[], language: "hi"|"en", fee_mode: "fee"|"bpl", period?: string }
// returns: { text, model, warnings[] }  -- text is plain text; the user edits it before sharing.
import { RTI_DRAFT_SYSTEM_PROMPT, withLanguage } from "../_shared/prompts.ts";
import { audit, cors, generate, json, model } from "../_shared/gemini.ts";
import { findAccusations, unknownNumbers } from "../_shared/safety.ts";

const ALLOWED_WORK_KEYS = [
  "id", "title", "tender_id", "nit_ref", "department", "division_name", "org_chain", "district", "place_name",
  "estimated_value", "awarded_value", "revised_value", "nit_date", "award_date", "stipulated_end_date",
  "actual_end_date", "status", "contractor_name", "source_url",
];

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  let body: any;
  try { body = await req.json(); } catch { return json({ error: "invalid JSON" }, 400); }
  const lang = body.language === "en" ? "en" : "hi";
  const questions: string[] = Array.isArray(body.questions) ? body.questions.slice(0, 20).map(String) : [];
  if (!body.work || !questions.length) return json({ error: "work and questions are required" }, 400);

  // Only whitelisted, public-source fields go to the model (no applicant personal data).
  const work: Record<string, unknown> = {};
  for (const k of ALLOWED_WORK_KEYS) if (body.work[k] != null) work[k] = body.work[k];
  const input = JSON.stringify({
    WORK_JSON: work,
    QUESTIONS: questions,
    FEE: body.fee_mode === "bpl" ? "BPL applicant - fee exempt (BPL proof attached)" : "Rs 10 fee paid",
    PERIOD_OF_INFORMATION: body.period ?? null,
  });
  const system = withLanguage(RTI_DRAFT_SYSTEM_PROMPT, lang);
  const m = model(body.complex ? "pro" : "flash");
  try {
    const text = await generate(system, input, m);
    const warnings: string[] = [];
    const acc = findAccusations(text);
    if (acc.length) warnings.push(`accusatory words removed check failed: ${acc.join(", ")}`);
    const unk = unknownNumbers(text, input);
    if (unk.length) warnings.push(`numbers not present in input: ${unk.join(", ")}`);
    await audit("rti_draft", m, system, input, text);
    // If the draft breaks the safety rules we do not return it; the app falls back to its local template.
    if (warnings.length) return json({ text: null, model: m, warnings, fallback: true }, 422);
    return json({ text, model: m, warnings });
  } catch (e) {
    return json({ error: String(e) }, 502);
  }
});
