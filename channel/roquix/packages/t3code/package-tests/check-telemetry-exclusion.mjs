import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { createServer as createHttpServer } from "node:http";
import { createServer as createTcpServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";

// Probe the bundle as well as startup. Events for turns and subagents require a
// live provider to exercise and must not survive in lazily loaded chunks.
const dist = process.argv[2];
const excluded = /ingest\.t3\.codes|server\.boot\.heartbeat|provider\.turn\.completed|mcp\.delegated_task\.finished|telemetry-health\.json/;
for (const file of readdirSync(dist, { recursive: true })) {
  if (!/\.[cm]?js$/.test(file)) continue;
  const match = readFileSync(join(dist, file), "utf8").match(excluded);
  assert.ok(!match, `Product telemetry in ${file}: ${match?.[0]}`);
}

const host = "127.0.0.1";
const home = mkdtempSync(join(tmpdir(), "t3-telemetry-test-"));
const requests = [];
const receiver = createHttpServer((request, response) => {
  requests.push(request.url.split("?")[0]);
  request.resume();
  response.writeHead(200, { "Content-Type": "application/json" });
  response.end("{}");
});

async function listen(server) {
  server.listen(0, host);
  await once(server, "listening");
  return server.address().port;
}

let server;
let closed;
try {
  const receiverUrl = `http://${host}:${await listen(receiver)}`;
  const reservation = createTcpServer();
  const port = await listen(reservation);
  await new Promise((resolve) => reservation.close(resolve));

  // Run the installed backend directly so the launcher's opt-out cannot mask a regression.
  server = spawn(process.execPath, [
    join(dist, "bin.mjs"), "serve", "--host", host, "--port", String(port),
    "--base-dir", home,
  ], {
    cwd: home,
    env: {
      HOME: home,
      PATH: "/nonexistent",
      T3CODE_TELEMETRY_ENABLED: "true",
      T3CODE_TELEMETRY_HOST: receiverUrl,
      T3CODE_TELEMETRY_FLUSH_BATCH_SIZE: "1",
      T3CODE_TELEMETRY_TIER: "full",
      T3CODE_OTEL_SDK_DISABLED: "false",
      OTEL_EXPORTER_OTLP_ENDPOINT: receiverUrl,
      T3CODE_OTLP_EXPORT_INTERVAL_MS: "500",
    },
    stdio: "ignore",
  });
  closed = once(server, "close");
  const base = `http://${host}:${port}`;
  const deadline = Date.now() + 30_000;
  while (true) {
    assert.equal(server.exitCode, null, "backend exited before serving requests");
    assert.ok(Date.now() < deadline, "backend did not start");
    const response = await fetch(base, { signal: AbortSignal.timeout(1000) }).catch(() => null);
    if (response?.ok) {
      assert.match(await response.text(), /<html/i);
      break;
    }
    await delay(100);
  }
  const response = await fetch(`${base}/api/auth/websocket-ticket`, { method: "POST" });
  assert.equal(response.status, 401, "the backend should process the unauthenticated request");

  // Upstream flushes product analytics every ten seconds. Also observe the shutdown flush.
  await delay(12_000);
  assert.equal(server.exitCode, null, "backend exited during the observation window");
  assert.equal(server.signalCode, null);
  for (const file of ["anonymous-id", "telemetry-health.json"]) {
    assert.ok(!existsSync(join(home, "userdata", file)), `Unexpected telemetry file: ${file}`);
  }
} finally {
  if (server && server.exitCode === null && server.signalCode === null) {
    server.kill("SIGTERM");
    const timeout = setTimeout(() => server.kill("SIGKILL"), 10_000);
    try {
      await closed;
    } finally {
      clearTimeout(timeout);
    }
  }
  if (receiver.listening) await new Promise((resolve) => receiver.close(resolve));
  rmSync(home, { recursive: true, force: true });
}
assert.deepEqual(requests, [], "the backend sent analytics or OTLP data");
