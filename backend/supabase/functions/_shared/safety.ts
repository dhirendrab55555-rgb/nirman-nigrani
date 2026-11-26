// Spec 8.3 guards applied to every AI output before it is returned.

const ACCUSATION_WORDS = [
  "corrupt", "corruption", "guilty", "fraud", "scam", "thief", "embezzl", "bribe",
  "भ्रष्ट", "भ्रष्टाचार", "दोषी", "घोटाला", "चोर", "रिश्वत",
];

// Numbers that legitimately appear in any RTI application even if absent from WORK_JSON.
const ALLOWED_NUMBERS = new Set(["2005", "6", "1", "2", "10", "30", "90", "4"]);

export function findAccusations(text: string): string[] {
  const low = text.toLowerCase();
  return ACCUSATION_WORDS.filter((w) => low.includes(w));
}

/** Every number of 2+ digits in the output must appear in the input JSON (no invented amounts/dates). */
export function unknownNumbers(output: string, input: string, extraAllowed: string[] = []): string[] {
  const norm = (s: string) => s.replace(/,/g, "");
  const inNums = new Set((norm(input).match(/\d+(?:\.\d+)?/g) ?? []));
  // dates: allow each component of ISO dates in the input as DD-MM-YYYY too
  const allowed = new Set([...ALLOWED_NUMBERS, ...extraAllowed]);
  const outNums = norm(output).match(/\d+(?:\.\d+)?/g) ?? [];
  // question numbering 1..20 is allowed
  return [...new Set(outNums)].filter((n) => {
    if (allowed.has(n) || inNums.has(n)) return false;
    if (/^\d{1,2}$/.test(n) && Number(n) <= 20) return false;
    if ([...inNums].some((i) => i.includes(n) && n.length >= 2)) return false; // parts of dates / ids
    return true;
  });
}
