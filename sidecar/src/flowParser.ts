import Anthropic from "@anthropic-ai/sdk";
import type { ParsedFlow } from "./types.js";

const SYSTEM_PROMPT = `You are a QA planning assistant that converts a plain-language description of a user
flow into a structured, ordered list of accessibility-testing steps for a
screen-reader (VoiceOver) automation agent.

You will be given:
- The base URL of the web app under test.
- A free-text description of a flow, written by a non-technical product owner,
  describing what a user should be able to do and reach.

Produce a JSON array of steps. Each step represents ONE discrete thing the
screen-reader user needs to find and either read, fill, or activate before moving
to the next step. Keep steps atomic - do not combine multiple actions into one step.

For each step, output:
{
  "id": number,
  "description": string,           // human-readable, e.g. "Open the account menu from the tab bar"
  "expectedLabelHints": string[],  // likely accessible names VoiceOver might announce (include synonyms, e.g. ["Account", "Profile", "My Account"])
  "expectedRole": string | null,   // expected control type if inferable, e.g. "button", "tab", "textbox", "link"
  "action": "activate" | "read" | "fill",
  "fillValue": string | null       // only for action "fill" - use an obvious placeholder for sensitive fields, e.g. "test-password-123"
}

Rules:
- Infer reasonable intermediate steps even if the user didn't spell them out
  (e.g. "log in" implies: find username field, fill it, find password field,
  fill it, find and activate the submit/login control).
- Do not invent steps unrelated to the described flow.
- If the flow is ambiguous, still produce your best-guess ordered steps, and add
  a top-level "assumptions" field listing what you inferred so the user can correct it.
- Output ONLY valid JSON, no prose, in this exact shape:
{ "steps": [ ... ], "assumptions": [ "..." ] }`;

export async function parseFlow(
  promptText: string,
  baseURL: string
): Promise<ParsedFlow> {
  const client = new Anthropic();

  const response = await client.messages.create({
    model: "claude-sonnet-4-20250514",
    max_tokens: 4096,
    system: SYSTEM_PROMPT,
    messages: [
      {
        role: "user",
        content: `Base URL: ${baseURL}\n\nFlow description:\n${promptText}`,
      },
    ],
  });

  const textBlock = response.content.find((block) => block.type === "text");
  if (!textBlock || textBlock.type !== "text") {
    throw new Error("No text response from Claude");
  }

  // Extract JSON from the response (handle potential markdown code blocks)
  let jsonStr = textBlock.text.trim();
  const jsonMatch = jsonStr.match(/```(?:json)?\s*([\s\S]*?)\s*```/);
  if (jsonMatch) {
    jsonStr = jsonMatch[1];
  }

  const parsed = JSON.parse(jsonStr) as ParsedFlow;

  // Validate structure
  if (!Array.isArray(parsed.steps)) {
    throw new Error("Invalid response: missing steps array");
  }

  if (!parsed.assumptions) {
    parsed.assumptions = [];
  }

  return parsed;
}
