// Run from the repository root. Argument: installed Pi 1.7.0 coding-agent package.
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync, readdirSync, renameSync, rmSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { promisify } from 'node:util';

const { SessionManager } = await import(pathToFileURL(resolve(process.argv[2], 'dist/core/session-manager.js')));
const tmp = mkdtempSync(join(tmpdir(), 'gf-pi-responses-'));
const calls = [];
const server = createServer(async (req, res) => {
  let raw = ''; for await (const chunk of req) raw += chunk;
  const body = JSON.parse(raw);
  calls.push({ body, headers: req.headers });
  const message = { type: 'message', id: 'msg_local', role: 'assistant', content: [{ type: 'output_text', text: 'reply' }] };
  const result = {status: 'completed', output: [message]};
  const events = [{type:'response.output_text.delta', delta:'reply', output_index:0}, {type:'response.output_item.done', item:message, output_index:0}, {type:'response.completed', response:result}];
  const reply = body.stream ? events.map(e => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join('') : JSON.stringify(result);
  res.writeHead(200, { 'Content-Type': body.stream ? 'text/event-stream' : 'application/json', 'Content-Length': Buffer.byteLength(reply), 'Connection':'close' });
  res.end(reply);
});
try {
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const baseUrl = `http://127.0.0.1:${server.address().port}/v1`;
  mkdirSync(join(tmp, 'models/local'), { recursive: true });
  const json = (name, data) => writeFileSync(join(tmp, name), JSON.stringify(data));
  json('models/providers.json', ['local']);
  json('models/local.json', { name: 'local', baseUrl, api: 'responses', models: ['model'] });
  json('models/local/model.json', { id: 'model', name: 'model', baseUrl, contextWindow: 32000, maxTokens: 256 });
  json('auth.json', { local: { type: 'api_key', key: 'test-key' } });
  const run = async (dir, args, prompt) => {
    const count = calls.length;
    const pending = promisify(execFile)('gf', ['pi', '-p', '--mode', 'json', '--provider', 'local', '--model', 'model', '--no-skills', '--no-tools', '--session-dir', dir, ...args, prompt], { env: { ...process.env, PI_CODING_AGENT_DIR: tmp }, timeout: 30000 });
    pending.child.stdin.end();
    await pending;
    assert.equal(calls.length, count + 1);
    return calls.at(-1);
  };
  const checkId = ({body, headers}, id) => {
    assert.ok(id); assert.equal(body.prompt_cache_key, id);
    assert.equal(headers['session-id'], id); assert.equal(headers['x-client-request-id'], id);
  };
  for (const origin of ['gf', 'pi']) {
    const dir = join(tmp, origin); mkdirSync(dir);
    let manager;
    if (origin === 'gf') {
      const first = await run(dir, [], 'from gf');
      const file = join(dir, readdirSync(dir).find(f => f.endsWith('.jsonl')));
      const moved = join(dir, 'renamed.jsonl'); renameSync(file, moved);
      manager = SessionManager.open(moved); checkId(first, manager.getSessionId());
      assert.equal(manager.buildSessionContext().messages.at(-1).content[0].text, 'reply');
    } else manager = SessionManager.create(process.cwd(), dir);
    manager.appendMessage({role: 'user', content: 'from pi', timestamp: Date.now()});
    const leaf = manager.getLeafId();
    const next = await run(dir, ['-c'], 'continue in gf');
    checkId(next, manager.getSessionId());
    assert.match(JSON.stringify(next.body.input), /from pi/);
    const reopened = SessionManager.open(manager.getSessionFile());
    assert.equal(reopened.getSessionId(), manager.getSessionId());
    const branch = reopened.getBranch();
    assert.equal(branch.at(-2).parentId, leaf);
    assert.equal(branch.at(-1).parentId, branch.at(-2).id);
    assert.equal(reopened.buildSessionContext().messages.at(-1).content[0].text, 'reply');
  }
  assert.notEqual(calls[0].body.prompt_cache_key, calls.at(-1).body.prompt_cache_key);
  console.log('PASS: gf and Pi sessions resume in both directions with the same header ID, history, parent chain and wire cache key');
} finally { server.close(); rmSync(tmp, { recursive: true, force: true }); }
