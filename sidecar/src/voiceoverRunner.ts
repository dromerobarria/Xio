import { chromium, type Page, type BrowserContext, devices } from "playwright";
import { voiceOver } from "@guidepup/guidepup";
import { navigateStep, type VoiceOverAPI } from "./stepNavigator.js";
import type {
  StepDTO,
  OutgoingMessage,
  ActionPayload,
} from "./types.js";
import { mkdirSync } from "fs";
import { join } from "path";
import { tmpdir } from "os";

export async function executeRun(
  steps: StepDTO[],
  baseURL: string,
  requestId: string,
  sendMessage: (msg: OutgoingMessage) => void,
  deviceEmulation?: string
): Promise<void> {
  // Create temp directory for video
  const videoDir = join(tmpdir(), "xio-videos", requestId);
  mkdirSync(videoDir, { recursive: true });

  let browser;
  let context: BrowserContext;
  let page: Page;

  try {
    // Launch browser
    browser = await chromium.launch({ headless: false });

    // Set up context with optional device emulation
    const contextOptions: Parameters<typeof browser.newContext>[0] = {
      recordVideo: { dir: videoDir },
    };

    if (deviceEmulation && deviceEmulation in devices) {
      const device = devices[deviceEmulation];
      Object.assign(contextOptions, device);
    }

    context = await browser.newContext(contextOptions);
    page = await context.newPage();

    // Navigate to the base URL
    await page.goto(baseURL, { waitUntil: "networkidle" });

    // Start VoiceOver
    await voiceOver.start();

    // Create VoiceOver API wrapper for the navigator
    const voiceOverAPI: VoiceOverAPI = {
      async next() {
        await voiceOver.next();
        return {
          spokenPhrase: await voiceOver.lastSpokenPhrase(),
          itemText: await voiceOver.itemText(),
        };
      },
      async previous() {
        await voiceOver.previous();
        return {
          spokenPhrase: await voiceOver.lastSpokenPhrase(),
          itemText: await voiceOver.itemText(),
        };
      },
      async interact() {
        await voiceOver.interact();
        return {
          spokenPhrase: await voiceOver.lastSpokenPhrase(),
          itemText: await voiceOver.itemText(),
        };
      },
      async stopInteracting() {
        await voiceOver.stopInteracting();
        return {
          spokenPhrase: await voiceOver.lastSpokenPhrase(),
          itemText: await voiceOver.itemText(),
        };
      },
      async performAction(action: string) {
        if (action === "nextHeading") {
          await voiceOver.perform(voiceOver.keyboardCommands.findNextHeading);
        }
        return {
          spokenPhrase: await voiceOver.lastSpokenPhrase(),
          itemText: await voiceOver.itemText(),
        };
      },
      async act() {
        await voiceOver.act();
        return {
          spokenPhrase: await voiceOver.lastSpokenPhrase(),
          itemText: await voiceOver.itemText(),
        };
      },
      async type(text: string) {
        await voiceOver.type(text);
        return {
          spokenPhrase: await voiceOver.lastSpokenPhrase(),
          itemText: await voiceOver.itemText(),
        };
      },
      async lastSpokenPhrase() {
        return await voiceOver.lastSpokenPhrase();
      },
      async itemText() {
        return await voiceOver.itemText();
      },
    };

    // Focus the browser window for VoiceOver
    await voiceOver.interact();

    // Execute each step
    let passedSteps = 0;

    for (let i = 0; i < steps.length; i++) {
      const step = steps[i];

      // Notify step started
      sendMessage({
        type: "runEvent",
        requestId,
        event: "stepStarted",
        payload: { stepIndex: i },
      });

      // Navigate this step
      const result = await navigateStep(
        step,
        voiceOverAPI,
        (actionPayload: ActionPayload) => {
          sendMessage({
            type: "runEvent",
            requestId,
            event: "action",
            payload: { ...actionPayload, stepIndex: i },
          });
        }
      );

      if (result.matched) {
        passedSteps++;
      }

      // Send step result
      sendMessage({
        type: "runEvent",
        requestId,
        event: "stepResult",
        payload: {
          stepIndex: i,
          matched: result.matched,
          actionsTaken: result.actionsTaken,
          transcript: result.transcript,
          failureSummary: result.failureSummary,
        },
      });

      // Small delay between steps to let the page settle
      await new Promise((resolve) => setTimeout(resolve, 500));
    }

    // Stop VoiceOver
    await voiceOver.stop();

    // Get video path
    const video = page.video();
    await page.close();
    const videoPath = video ? await video.path() : undefined;

    await context.close();
    await browser.close();

    // Send run complete
    sendMessage({
      type: "runEvent",
      requestId,
      event: "runComplete",
      payload: {
        overallSuccess: passedSteps === steps.length,
        successRate: steps.length > 0 ? passedSteps / steps.length : 0,
        videoPath,
      },
    });
  } catch (error) {
    // Cleanup on error
    try {
      await voiceOver.stop();
    } catch {
      // Ignore cleanup errors
    }
    try {
      if (browser) await browser.close();
    } catch {
      // Ignore cleanup errors
    }

    sendMessage({
      type: "error",
      requestId,
      message: error instanceof Error ? error.message : String(error),
    });
  }
}
