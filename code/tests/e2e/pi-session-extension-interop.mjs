// Offline compatibility check. Run from the gfcode repository root with the
// path to an installed @earendil-works/pi-coding-agent package as argument.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const pkg = resolve(process.argv[2]);
assert.equal(JSON.parse(readFileSync(join(pkg, 'package.json'))).version, '1.7.0');
const { SessionManager } = await import(pathToFileURL(join(pkg, 'dist/core/session-manager.js')));
const dir = mkdtempSync(join(tmpdir(), 'gf-pi-1350-'));
try {
  const pi = SessionManager.create('/project', dir);
  pi.appendMessage({ role: 'user', content: 'start', timestamp: 1 });
  const leaf = pi.appendCustomEntry('plan.state', { phase: 'draft' });
  const sibling = pi.appendCustomMessageEntry('plan.note', 'sibling', true);
  const file = pi.getSessionFile();
  execFileSync('gf', ['-I', 'code', '-I', 'agent', '-I', 'ai', 'eval', `(begin
    (import (liii pi code core session-entry) (liii pi code core session-manager append))
    (append-session-entry-at-leaf! ${JSON.stringify(file)} ${JSON.stringify(leaf)}
      (lambda (id parent ts)
        (pi-session-custom-message-entry id parent ts "plan.note" "from gf" #f '(("n" . 1))))))`]);
  const reopened = SessionManager.open(file);
  const entry = reopened.getLeafEntry();
  assert.equal(entry.parentId, leaf);
  assert.equal(entry.customType, 'plan.note');
  assert.equal(entry.content, 'from gf');
  assert.equal(entry.display, false);
  assert.deepEqual(entry.details, { n: 1 });
  assert.equal(reopened.getEntry(sibling).content, 'sibling');
  assert.deepEqual(reopened.buildSessionContext().messages.map(m => m.content), ['start', 'from gf']);
  console.log('PASS: Pi 1.7.0 create → gf append → Pi reopen and project');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
