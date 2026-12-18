import fs from "node:fs";
import assert from "node:assert/strict";

const src = fs.readFileSync(new URL("../src/TallyBloxConnect.server.luau", import.meta.url), "utf8");
const lines = src.trimEnd().split("\n");

assert.ok(lines.length >= 100 && lines.length <= 150, `Expected ~100-150 lines, got ${lines.length}`);
assert.ok(src.includes("https://tally.lgvssolutions.com/v1/ingest/batch"), "Missing official endpoint");
assert.ok(src.includes('SDK_VERSION = "lite-1.0.0"'), "Missing SDK_VERSION");
assert.ok(src.includes("tb_live_COLE_SUA_CHAVE_AQUI"), "API_KEY must remain a safe placeholder");

const requiredEvents = [
  "server_heartbeat",
  "session_start",
  "session_end",
  "player_died",
  "prompt_triggered",
  "gamepass_prompt_finished",
];
for (const ev of requiredEvents) {
  assert.ok(src.includes(`"${ev}"`), `Missing event ${ev}`);
}

const codeOnly = lines.filter((l) => !l.trimStart().startsWith("--")).join("\n");

const forbiddenCodePatterns = [
  /loadstring/i,
  /getfenv/i,
  /setfenv/i,
  /InsertService/i,
  /ProcessReceipt/i,
  /DataStoreService/i,
  /require\s*\(/i,
  /LocalScript/i,
  /RemoteEvent/i,
  /DisplayName/i,
  /player\.Name/i,
  /TeleportData/i,
  /LaunchData/i,
];
for (const pat of forbiddenCodePatterns) {
  assert.ok(!pat.test(codeOnly), `Forbidden pattern found in code: ${pat}`);
}

const forbiddenSecretPatterns = [/sb_secret_/i, /service_role/i, /ghp_/i, /github_pat_/i];
for (const pat of forbiddenSecretPatterns) {
  assert.ok(!pat.test(src), `Forbidden secret pattern found: ${pat}`);
}

console.log(`OK: TallyBloxConnect.server.luau verified (${lines.length} lines, 6 events, 0 forbidden patterns).`);
