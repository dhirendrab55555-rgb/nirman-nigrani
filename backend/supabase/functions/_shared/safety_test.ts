import { assertEquals } from "jsr:@std/assert@1";
import { findAccusations, unknownNumbers } from "./safety.ts";
import { FLAG_EXPLAIN_PROMPT, RTI_DRAFT_SYSTEM_PROMPT, withLanguage } from "./prompts.ts";

Deno.test("accusation words are detected (en + hi)", () => {
  assertEquals(findAccusations("The firm is corrupt"), ["corrupt"]);
  assertEquals(findAccusations("ठेकेदार भ्रष्ट है").length > 0, true);
  assertEquals(findAccusations("Please provide the measurement book"), []);
});

Deno.test("numbers absent from input are reported", () => {
  const input = JSON.stringify({ WORK_JSON: { awarded_value: 1250000, stipulated_end_date: "2026-03-31", tender_id: "2026_PWD_512345_1" } });
  assertEquals(unknownNumbers("Amount Rs 12,50,000 due 31-03-2026 under Section 6(1) of RTI Act 2005, fee Rs 10", input), []);
  assertEquals(unknownNumbers("Amount Rs 99,00,000", input), ["9900000"]);
});

Deno.test("prompts are the spec text with language substituted", () => {
  const p = withLanguage(RTI_DRAFT_SYSTEM_PROMPT, "hi");
  assertEquals(p.includes("Write in Hindi."), true);
  assertEquals(p.startsWith("You draft RTI applications under the Right to Information Act, 2005, for Rajasthan."), true);
  assertEquals(withLanguage(FLAG_EXPLAIN_PROMPT, "en").includes("two short sentences in English"), true);
});
