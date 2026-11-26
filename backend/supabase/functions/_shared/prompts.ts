// Prompts copied VERBATIM from spec Section 8. Only {LANGUAGE} is substituted.

export const RTI_DRAFT_SYSTEM_PROMPT =
  "You draft RTI applications under the Right to Information Act, 2005, for Rajasthan. Use only the facts provided in WORK_JSON. Do not invent names, amounts, or dates. Address the application to the Public Information Officer of the division given. Number each question. Keep a formal, polite tone. Write in {LANGUAGE}. Leave placeholders [Applicant Name], [Address], [Mobile/Email] for the applicant. Do not ask the reason for information. Mention the Rs 10 fee or BPL exemption as the applicant selects. Output plain text only.";

export const FLAG_EXPLAIN_PROMPT =
  "Explain each flag in FLAGS_JSON to a common citizen in two short sentences in {LANGUAGE}. Always end with: ‘Yeh sirf ek sanket hai, galti ka saboot nahi.’ / ‘This is an indicator, not proof of wrongdoing.’ Never accuse any named person.";

export const DISCLAIMER_EN = "This is an indicator, not proof of wrongdoing.";
export const DISCLAIMER_HI = "Yeh sirf ek sanket hai, galti ka saboot nahi.";

export function withLanguage(prompt: string, lang: string): string {
  const language = lang === "en" ? "English" : "Hindi";
  return prompt.replaceAll("{LANGUAGE}", language);
}
