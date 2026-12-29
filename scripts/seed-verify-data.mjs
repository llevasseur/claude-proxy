#!/usr/bin/env node
/**
 * Writes made-up captures for driving claude's dashboard without the live corpus: request
 * sidecars, request bodies and transcripts, plus an `env.sh` that points every path, port
 * and hosted store the stack reads away from the real ones.
 * `docs/verify/features/README.md` is the procedure that uses it.
 *
 * Usage: node scripts/seed-verify-data.mjs <new directory>
 */
import { existsSync, mkdirSync, readdirSync, utimesSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { join, resolve } from 'node:path';

const target = process.argv[2];
if (!target) {
  console.error('usage: node scripts/seed-verify-data.mjs <new directory>');
  process.exit(1);
}
const root = resolve(target);
// Never write among real captures: the target must be new or empty.
if (existsSync(root) && readdirSync(root).length > 0) {
  console.error(`${root} is not empty`);
  process.exit(1);
}
const logs = join(root, 'logs');
const sessions = join(logs, 'sessions');
mkdirSync(sessions, { recursive: true });
mkdirSync(join(logs, 'commands'));

const now = Date.now();
const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;

const TOOLS = [
  { name: 'Bash', description: 'Run a shell command. '.repeat(60), input_schema: { type: 'object' } },
  { name: 'Read', description: 'Read a file. '.repeat(20), input_schema: { type: 'object' } },
];
const SYSTEM = [{ type: 'text', text: `# Demo system prompt\n\n${'Answer briefly. '.repeat(80)}` }];
const bytes = (value) => Buffer.byteLength(JSON.stringify(value));

/** One captured request: the sidecar and the body beside it. `turn` grows the conversation. */
function writeRequest({ at, model, threadId, sessionId, prompt, turn }) {
  const timestamp = new Date(at).toISOString();
  const base = `${timestamp.replace(/[:.]/g, '-').replace('Z', '')}_anthropic`;
  const messages = [{ role: 'user', content: prompt }];
  for (let i = 1; i < turn; i++) {
    messages.push({ role: 'assistant', content: `Demo answer ${i}` }, { role: 'user', content: `Demo follow-up ${i}` });
  }
  const body = { model, system: SYSTEM, tools: TOOLS, messages, stream: true };
  const cacheRead = 10_000 * turn;
  writeFileSync(join(logs, `${base}.request.txt`), JSON.stringify(body));
  writeFileSync(
    join(logs, `${base}.audit.json`),
    JSON.stringify({
      timestamp,
      model,
      endpoint: 'POST /v1/messages',
      statusCode: 200,
      session: {
        sessionId,
        app: 'cli',
        userAgent: 'demo',
        account: null,
        metadataSessionId: sessionId,
        deviceId: null,
        threadId,
      },
      tokens: { input: 1000, output: 500, cacheRead, cacheCreation: 2000, realInput: 3000 + cacheRead },
      request: {
        toolCount: TOOLS.length,
        toolsBytes: bytes(TOOLS),
        systemBytes: bytes(SYSTEM),
        totalBytes: bytes(body),
      },
      tools: TOOLS.map((tool) => ({
        name: tool.name,
        bytes: bytes(tool),
        estTokens: Math.round(bytes(tool) / 2.78),
      })),
      // The allowance the usage meters read.
      rateLimit: {
        'anthropic-ratelimit-unified-5h-utilization': '0.42',
        'anthropic-ratelimit-unified-5h-reset': new Date(now + 180 * MINUTE).toISOString(),
        'anthropic-ratelimit-unified-7d-utilization': '0.31',
        'anthropic-ratelimit-unified-7d-reset': new Date(now + 3 * DAY).toISOString(),
      },
    }),
  );
}

// Oldest first: ten sessions before today fill the first suggestion window, and the error
// the first two share makes the suggestion rules fire.
for (let n = 1; n <= 12; n++) {
  // Seconds rather than hours before now, so a run just after midnight still lands on today.
  const started = n > 10 ? now - (13 - n) * 10_000 : now - (3 - Math.floor((n - 1) / 4)) * DAY + n * 1000;
  const threadId = `dede${String(n).padStart(12, '0')}`;
  const sessionId = `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
  const model = n % 2 === 0 ? 'claude-opus-5' : 'claude-sonnet-5';
  const prompt = `Demo task ${n}: tidy the sample config`;
  const transcript = [
    '',
    `# Session ${threadId}`,
    `- model: ${model}`,
    `- session: ${sessionId}`,
    `- started: ${new Date(started).toISOString()}`,
    `- title: Demo session ${n}`,
    `- subtitle: ${prompt}`,
    '',
    `## Task: ${prompt}`,
    '- decided: Read the config before changing it',
    '- ▸ Read(file_path=/srv/demo/config.json)',
    ...(n <= 2 ? ["- ✗ EACCES: permission denied, open '/srv/demo/config.json'"] : []),
    '- ▸ Bash(command=npm test)',
    `- done: Demo result ${n}`,
    '',
  ];
  const file = join(sessions, `${threadId}.md`);
  writeFileSync(file, transcript.join('\n'));
  utimesSync(file, new Date(started), new Date(started));
  // Where the server reads the opening prompt that titles a thread.
  writeFileSync(join(sessions, `${threadId}.state.json`), JSON.stringify({ root: prompt }));

  const turns = n === 12 ? 3 : 1;
  for (let turn = 1; turn <= turns; turn++) {
    writeRequest({ at: started + turn * 1000, model, threadId, sessionId, prompt, turn });
  }
}

/** Two free ports, held open together so they differ. Fixed ones would let another worktree's app answer. */
async function freePorts() {
  const servers = [createServer(), createServer()];
  const ports = await Promise.all(
    servers.map((server) => new Promise((done) => server.listen(0, '127.0.0.1', () => done(server.address().port)))),
  );
  await Promise.all(servers.map((server) => new Promise((done) => server.close(done))));
  return ports.map(String);
}
const [serverPort, adminPort] = await freePorts();
// Not a git checkout, so the pull requests page cannot read or push the real repository.
const repo = join(root, 'repo');
mkdirSync(repo);

// An empty value still beats the one in a linked `.env`, which is what turns a hosted store off.
const env = {
  LOG_DIR: logs,
  DIGEST_ARCHIVE_DIR: join(root, 'archive'),
  CLAUDE_PROJECTS: join(root, 'projects'),
  CLAUDE_JOBS: join(root, 'jobs'),
  COMMANDS_DIR: join(root, 'commands'),
  CLAUDE_SETTINGS: join(root, 'settings.json'),
  CLAUDE_SYSTEM_PROMPT: join(root, 'CLAUDE.md'),
  CLAUDE_SHELL_RC: join(root, 'zshrc'),
  CLAUDE_CLI_VERSIONS: join(root, 'cli-versions'),
  MY_COMMAND_JEV_RECORD_DIR: join(root, 'jev'),
  REPO_DIR: repo,
  REPO_SLUG: '',
  HOST: '127.0.0.1',
  CLAUDE_SERVER_PORT: serverPort,
  ADMIN_PORT: adminPort,
  VITE_API_BASE: `http://127.0.0.1:${serverPort}`,
  CHAT_ALLOWED_ORIGINS: `http://127.0.0.1:${adminPort}`,
  // Ports with no listener, so neither the live proxy nor net's server is reached.
  CLAUDE_PROXY_URL: 'http://127.0.0.1:18787',
  CHAT_BASE_URL: 'http://127.0.0.1:18787',
  VITE_NET_SERVER_URL: 'http://127.0.0.1:18531',
  CONCEPTS_URL: '',
  CONCEPTS_TOKEN: '',
  NOTES_URL: '',
  NOTES_TOKEN: '',
  IDEAS_URL: '',
  IDEAS_TOKEN: '',
  // No CLI and no key, so the chat box cannot start a real agent.
  ANTHROPIC_API_KEY: '',
  CHAT_TRANSPORT: 'cli',
  CHAT_CLI_PATH: join(root, 'no-claude'),
};
const quote = (value) => `'${value.replaceAll("'", "'\\''")}'`;
writeFileSync(
  join(root, 'env.sh'),
  `${Object.entries(env)
    .map(([key, value]) => `export ${key}=${quote(value)}`)
    .join('\n')}\n`,
);
console.log(`seeded ${root}; dashboard http://127.0.0.1:${adminPort}/, server :${serverPort}`);
