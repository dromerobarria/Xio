import Anthropic from "@anthropic-ai/sdk";
import type {
  StepDTO,
  NavigatorDecision,
  StepNavigationResult,
  TranscriptEntryDTO,
  ActionPayload,
} from "./types.js";

const NAVIGATOR_SYSTEM_PROMPT = `You are operating a real VoiceOver session against a live web page on behalf of a
blind user, trying to complete one specific step of a larger flow. You do not
control the page directly - you can only issue screen-reader navigation commands
and observe what VoiceOver reports back, exactly like a blind user would.

You will be given, on every turn:
- The current target step: { description, expectedLabelHints, expectedRole, action, fillValue }
- The log of VoiceOver actions taken and phrases spoken so far during this step
  (most recent last).
- The single most recent spoken phrase and item text from VoiceOver.
- The number of actions already taken on this step and the maximum allowed.

Available actions, exactly as named:
- "next"            // VO-Right Arrow: move to next item
- "previous"        // VO-Left Arrow: move to previous item
- "interact"        // VO-Shift-Down: drill into a container/table/group
- "stopInteracting" // VO-Shift-Up: back out of a container
- "nextHeading"     // jump to next heading - prefer this over long linear scans
- "act"             // VO-Space: activate/click the focused item
- "type"            // type fillValue into the currently focused field (only for "fill" steps, only once a text field is focused)
- "giveUp"          // declare this step unreachable after reasonable effort

Decide the single next action. Match loosely, the way a real listener would -
"Profile, button" satisfies an expectedLabelHints entry of "Profile" even with
extra role/state words attached.

Respond with ONLY this JSON:
{
  "action": "next" | "previous" | "interact" | "stopInteracting" | "nextHeading" | "act" | "type" | "giveUp",
  "matchedTarget": boolean,
  "confidence": number,
  "reasoning": string
}`;

const MAX_ACTIONS_PER_STEP = 30;

export interface VoiceOverAPI {
  next(): Promise<{ spokenPhrase: string; itemText: string }>;
  previous(): Promise<{ spokenPhrase: string; itemText: string }>;
  interact(): Promise<{ spokenPhrase: string; itemText: string }>;
  stopInteracting(): Promise<{ spokenPhrase: string; itemText: string }>;
  performAction(action: string): Promise<{ spokenPhrase: string; itemText: string }>;
  act(): Promise<{ spokenPhrase: string; itemText: string }>;
  type(text: string): Promise<{ spokenPhrase: string; itemText: string }>;
  lastSpokenPhrase(): Promise<string>;
  itemText(): Promise<string>;
}

export async function navigateStep(
  step: StepDTO,
  voiceOverAPI: VoiceOverAPI,
  onAction: (payload: ActionPayload) => void,
  maxActions: number = MAX_ACTIONS_PER_STEP
): Promise<StepNavigationResult> {
  const client = new Anthropic();
  const transcript: TranscriptEntryDTO[] = [];
  const conversationMessages: { role: "user" | "assistant"; content: string }[] = [];

  // Get initial VoiceOver state
  let currentSpokenPhrase = await voiceOverAPI.lastSpokenPhrase();
  let currentItemText = await voiceOverAPI.itemText();

  for (let actionCount = 0; actionCount < maxActions; actionCount++) {
    // Build the user message for this turn
    const userMessage = buildUserMessage(
      step,
      transcript,
      currentSpokenPhrase,
      currentItemText,
      actionCount,
      maxActions
    );

    conversationMessages.push({ role: "user", content: userMessage });

    // Ask Claude what to do next
    const response = await client.messages.create({
      model: "claude-sonnet-4-20250514",
      max_tokens: 512,
      system: NAVIGATOR_SYSTEM_PROMPT,
      messages: conversationMessages,
    });

    const textBlock = response.content.find((block) => block.type === "text");
    if (!textBlock || textBlock.type !== "text") {
      throw new Error("No text response from navigator");
    }

    // Parse the decision
    let decision: NavigatorDecision;
    try {
      let jsonStr = textBlock.text.trim();
      const jsonMatch = jsonStr.match(/```(?:json)?\s*([\s\S]*?)\s*```/);
      if (jsonMatch) jsonStr = jsonMatch[1];
      decision = JSON.parse(jsonStr);
    } catch {
      // If we can't parse, try to continue with "next"
      decision = {
        action: "next",
        matchedTarget: false,
        confidence: 0,
        reasoning: "Failed to parse AI response, defaulting to next",
      };
    }

    conversationMessages.push({ role: "assistant", content: textBlock.text });

    // Check if the target is matched and action should be performed
    if (decision.matchedTarget && decision.action !== "giveUp") {
      // Execute the final action (activate, type, or just read)
      let result = { spokenPhrase: currentSpokenPhrase, itemText: currentItemText };

      if (step.action === "activate" && decision.action === "act") {
        result = await voiceOverAPI.act();
      } else if (step.action === "fill" && decision.action === "type" && step.fillValue) {
        result = await voiceOverAPI.type(step.fillValue);
      }
      // For "read" action, no additional VoiceOver action needed

      const entry: TranscriptEntryDTO = {
        action: decision.action,
        spokenPhrase: result.spokenPhrase,
        itemText: result.itemText,
        reasoning: decision.reasoning,
      };
      transcript.push(entry);

      onAction({
        stepIndex: step.id,
        action: decision.action,
        spokenPhrase: result.spokenPhrase,
        itemText: result.itemText,
        reasoning: decision.reasoning,
      });

      return {
        matched: true,
        actionsTaken: actionCount + 1,
        transcript,
      };
    }

    // Handle giveUp
    if (decision.action === "giveUp") {
      const entry: TranscriptEntryDTO = {
        action: "giveUp",
        spokenPhrase: currentSpokenPhrase,
        itemText: currentItemText,
        reasoning: decision.reasoning,
      };
      transcript.push(entry);

      onAction({
        stepIndex: step.id,
        action: "giveUp",
        spokenPhrase: currentSpokenPhrase,
        itemText: currentItemText,
        reasoning: decision.reasoning,
      });

      return {
        matched: false,
        actionsTaken: actionCount + 1,
        transcript,
        failureSummary: decision.reasoning,
      };
    }

    // Execute the navigation action
    let result: { spokenPhrase: string; itemText: string };
    switch (decision.action) {
      case "next":
        result = await voiceOverAPI.next();
        break;
      case "previous":
        result = await voiceOverAPI.previous();
        break;
      case "interact":
        result = await voiceOverAPI.interact();
        break;
      case "stopInteracting":
        result = await voiceOverAPI.stopInteracting();
        break;
      case "nextHeading":
        result = await voiceOverAPI.performAction("nextHeading");
        break;
      case "act":
        result = await voiceOverAPI.act();
        break;
      case "type":
        if (step.fillValue) {
          result = await voiceOverAPI.type(step.fillValue);
        } else {
          result = { spokenPhrase: currentSpokenPhrase, itemText: currentItemText };
        }
        break;
      default:
        result = await voiceOverAPI.next();
    }

    currentSpokenPhrase = result.spokenPhrase;
    currentItemText = result.itemText;

    const entry: TranscriptEntryDTO = {
      action: decision.action,
      spokenPhrase: result.spokenPhrase,
      itemText: result.itemText,
      reasoning: decision.reasoning,
    };
    transcript.push(entry);

    onAction({
      stepIndex: step.id,
      action: decision.action,
      spokenPhrase: result.spokenPhrase,
      itemText: result.itemText,
      reasoning: decision.reasoning,
    });
  }

  // Max actions reached
  return {
    matched: false,
    actionsTaken: maxActions,
    transcript,
    failureSummary: `Max actions (${maxActions}) reached without matching step target.`,
  };
}

function buildUserMessage(
  step: StepDTO,
  transcript: TranscriptEntryDTO[],
  currentSpokenPhrase: string,
  currentItemText: string,
  actionCount: number,
  maxActions: number
): string {
  let msg = `Target step: ${JSON.stringify({
    description: step.description,
    expectedLabelHints: step.expectedLabelHints,
    expectedRole: step.expectedRole,
    action: step.action,
    fillValue: step.fillValue,
  })}\n\n`;

  if (transcript.length > 0) {
    msg += `Actions taken so far this step:\n`;
    for (const entry of transcript.slice(-10)) {
      msg += `  - ${entry.action} -> spoke: "${entry.spokenPhrase}" | item: "${entry.itemText}"\n`;
    }
    msg += `\n`;
  }

  msg += `Most recent VoiceOver output:\n`;
  msg += `  Spoken phrase: "${currentSpokenPhrase}"\n`;
  msg += `  Item text: "${currentItemText}"\n\n`;

  msg += `Actions taken: ${actionCount} / ${maxActions} max\n`;
  msg += `\nWhat is your next action?`;

  return msg;
}
