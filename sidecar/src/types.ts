// Types shared between sidecar components and mirrored in Swift DTOs

export interface StepDTO {
  id: number;
  description: string;
  expectedLabelHints: string[];
  expectedRole?: string;
  action: "activate" | "read" | "fill";
  fillValue?: string;
}

export interface ParsedFlow {
  steps: StepDTO[];
  assumptions: string[];
}

// WebSocket message types - incoming from Swift
export type IncomingMessage =
  | {
      type: "parseFlow";
      requestId: string;
      baseURL: string;
      promptText: string;
    }
  | {
      type: "startRun";
      requestId: string;
      baseURL: string;
      steps: StepDTO[];
      deviceEmulation?: string;
    };

// WebSocket message types - outgoing to Swift
export type OutgoingMessage =
  | {
      type: "flowParsed";
      requestId: string;
      steps: StepDTO[];
      assumptions: string[];
    }
  | {
      type: "runEvent";
      requestId: string;
      event: RunEventKind;
      payload: RunEventPayload;
    }
  | {
      type: "error";
      requestId: string;
      message: string;
    };

export type RunEventKind = "stepStarted" | "action" | "stepResult" | "runComplete";

export type RunEventPayload =
  | StepStartedPayload
  | ActionPayload
  | StepResultPayload
  | RunCompletePayload;

export interface StepStartedPayload {
  stepIndex: number;
}

export interface ActionPayload {
  stepIndex: number;
  action: string;
  spokenPhrase: string;
  itemText: string;
  reasoning: string;
}

export interface StepResultPayload {
  stepIndex: number;
  matched: boolean;
  actionsTaken: number;
  transcript: TranscriptEntryDTO[];
  failureSummary?: string;
}

export interface RunCompletePayload {
  overallSuccess: boolean;
  successRate: number;
  videoPath?: string;
}

export interface TranscriptEntryDTO {
  action: string;
  spokenPhrase: string;
  itemText: string;
  reasoning: string;
}

// Step Navigator types
export interface NavigatorDecision {
  action:
    | "next"
    | "previous"
    | "interact"
    | "stopInteracting"
    | "nextHeading"
    | "act"
    | "type"
    | "giveUp";
  matchedTarget: boolean;
  confidence: number;
  reasoning: string;
}

export interface StepNavigationResult {
  matched: boolean;
  actionsTaken: number;
  transcript: TranscriptEntryDTO[];
  failureSummary?: string;
}
