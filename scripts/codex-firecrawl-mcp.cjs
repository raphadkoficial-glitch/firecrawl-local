#!/usr/bin/env node
const { execFileSync, spawn } = require("child_process");
const path = require("path");

const scriptDir = __dirname;
const ensureScript = path.join(scriptDir, "ensure-firecrawl.sh");
const stopScript = path.join(scriptDir, "stop-firecrawl.sh");

function runHook(scriptPath) {
  try {
    execFileSync("bash", [scriptPath], {
      env: process.env,
      stdio: "ignore",
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`[codex-firecrawl-mcp] hook failed: ${message}\n`);
  }
}

const child = spawn("npx", ["-y", "firecrawl-mcp"], {
  env: process.env,
  stdio: ["pipe", "pipe", "pipe"],
});

child.stdout.pipe(process.stdout);
child.stderr.pipe(process.stderr);

child.on("exit", (code, signal) => {
  if (signal) {
    process.kill(process.pid, signal);
    return;
  }
  process.exit(code ?? 0);
});

child.on("error", (error) => {
  process.stderr.write(`[codex-firecrawl-mcp] failed to start firecrawl-mcp: ${error.message}\n`);
  process.exit(1);
});

process.on("SIGINT", () => child.kill("SIGINT"));
process.on("SIGTERM", () => child.kill("SIGTERM"));

function readHeaderBoundary(buffer) {
  const crlf = buffer.indexOf("\r\n\r\n");
  if (crlf !== -1) {
    return { index: crlf, separatorLength: 4 };
  }

  const lf = buffer.indexOf("\n\n");
  if (lf !== -1) {
    return { index: lf, separatorLength: 2 };
  }

  return null;
}

function getContentLength(headerText) {
  const match = headerText.match(/^Content-Length:\s*(\d+)/im);
  return match ? Number.parseInt(match[1], 10) : null;
}

let buffer = Buffer.alloc(0);

function handleFrame(frame) {
  runHook(ensureScript);
  child.stdin.write(frame);
  runHook(stopScript);
}

function handleJsonPayload(payload) {
  handleFrame(`${payload.replace(/\r?\n$/, "")}\n`);
}

process.stdin.on("data", (chunk) => {
  buffer = Buffer.concat([buffer, chunk]);

  while (true) {
    const boundary = readHeaderBoundary(buffer);

    if (!boundary) {
      const newline = buffer.indexOf("\n");
      if (newline === -1) {
        return;
      }

      const frame = buffer.subarray(0, newline + 1);
      buffer = buffer.subarray(newline + 1);

      handleFrame(frame);
      continue;
    }

    const headerText = buffer
      .subarray(0, boundary.index)
      .toString("utf8");

    const contentLength = getContentLength(headerText);
    if (contentLength === null) {
      const newline = buffer.indexOf("\n");
      if (newline === -1) {
        return;
      }

      const frame = buffer.subarray(0, newline + 1);
      buffer = buffer.subarray(newline + 1);

      handleFrame(frame);
      continue;
    }

    const messageLength =
      boundary.index + boundary.separatorLength + contentLength;

    if (buffer.length < messageLength) {
      return;
    }

    const payload = buffer
      .subarray(boundary.index + boundary.separatorLength, messageLength)
      .toString("utf8");
    buffer = buffer.subarray(messageLength);

    handleJsonPayload(payload);
  }
});

process.stdin.on("end", () => {
  child.stdin.end();
});
