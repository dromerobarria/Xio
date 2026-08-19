import { WebSocketServer, type WebSocket } from "ws";
import { parseFlow } from "./flowParser.js";
import { executeRun } from "./voiceoverRunner.js";
import type { IncomingMessage, OutgoingMessage } from "./types.js";

// Create WebSocket server on ephemeral port, bound to localhost only
const wss = new WebSocketServer({ host: "127.0.0.1", port: 0 });

wss.on("listening", () => {
  const addr = wss.address();
  if (typeof addr === "object" && addr !== null) {
    // Print port to stdout — Swift's SidecarManager reads this line
    process.stdout.write(`${addr.port}\n`);
  }
});

wss.on("connection", (ws: WebSocket) => {
  const sendMessage = (msg: OutgoingMessage) => {
    if (ws.readyState === ws.OPEN) {
      ws.send(JSON.stringify(msg));
    }
  };

  ws.on("message", async (raw: Buffer) => {
    let msg: IncomingMessage;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      sendMessage({
        type: "error",
        requestId: "unknown",
        message: "Invalid JSON message",
      });
      return;
    }

    switch (msg.type) {
      case "parseFlow": {
        try {
          const result = await parseFlow(msg.promptText, msg.baseURL);
          sendMessage({
            type: "flowParsed",
            requestId: msg.requestId,
            steps: result.steps,
            assumptions: result.assumptions,
          });
        } catch (error) {
          sendMessage({
            type: "error",
            requestId: msg.requestId,
            message:
              error instanceof Error ? error.message : "Flow parsing failed",
          });
        }
        break;
      }

      case "startRun": {
        // Run executes asynchronously, streaming events back via sendMessage
        executeRun(
          msg.steps,
          msg.baseURL,
          msg.requestId,
          sendMessage,
          msg.deviceEmulation
        ).catch((error) => {
          sendMessage({
            type: "error",
            requestId: msg.requestId,
            message:
              error instanceof Error ? error.message : "Run execution failed",
          });
        });
        break;
      }

      default: {
        sendMessage({
          type: "error",
          requestId: (msg as { requestId?: string }).requestId || "unknown",
          message: `Unknown message type: ${(msg as { type: string }).type}`,
        });
      }
    }
  });

  ws.on("error", (error) => {
    console.error("WebSocket error:", error.message);
  });
});

// Handle graceful shutdown
process.on("SIGTERM", () => {
  wss.close(() => {
    process.exit(0);
  });
});

process.on("SIGINT", () => {
  wss.close(() => {
    process.exit(0);
  });
});
