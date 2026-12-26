/**
 * Tests check-commits.mjs in a repository of its own: node --test Scripts/check-commits.test.mjs
 *
 * Every rule has a commit that has to pass and one that has to fail.
 */
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { afterEach, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), 'check-commits.mjs');
const PROJECT = 'echno-ios.xcodeproj/project.pbxproj';
// None of the settings, hooks or signatures of whoever runs this.
const ENV = { ...process.env, GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_SYSTEM: '/dev/null' };
for (const name of ['GIT_DIR', 'GIT_INDEX_FILE', 'GITHUB_ACTIONS', 'PR_TEXT']) delete ENV[name];

let folder;
const git = (...args) =>
  execFileSync('git', ['-c', 'user.name=Test', '-c', 'user.email=test@example.com', ...args], {
    cwd: folder,
    env: ENV,
    encoding: 'utf8',
  });
const lines = (number) => 'line\n'.repeat(number);

function write(path, text) {
  mkdirSync(dirname(join(folder, path)), { recursive: true });
  writeFileSync(join(folder, path), text);
}

function commit(message, files) {
  for (const [path, text] of Object.entries(files)) write(path, text);
  git('add', '--all');
  git('commit', '--quiet', '--message', message);
}

/** Stages the files and checks them with the message, as the hook does. */
function checkCommit(message, files = { 'a.txt': lines(1) }) {
  for (const [path, text] of Object.entries(files)) write(path, text);
  git('add', '--all');
  write('.git/MESSAGE', message);
  return run('commit', join(folder, '.git/MESSAGE'));
}

const checkPullRequest = (text = '') => run('pr', 'base', 'HEAD', { PR_TEXT: text });

function run(...args) {
  const extra = typeof args.at(-1) === 'object' ? args.pop() : {};
  const result = spawnSync('node', [SCRIPT, ...args], {
    cwd: folder,
    env: { ...ENV, ...extra },
    encoding: 'utf8',
  });
  return { ok: result.status === 0, text: result.stdout + result.stderr };
}

function passes(result) {
  assert.ok(result.ok, result.text);
}

function fails(result, reason) {
  assert.ok(!result.ok, `It should have failed:\n${result.text}`);
  assert.match(result.text, reason);
}

beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'check-commits-'));
  git('init', '--quiet');
  commit('Start', { [PROJECT]: 'MARKETING_VERSION = 1.0;\n', 'CHANGELOG.md': '# Changelog\n' });
  git('branch', 'base');
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

test('A commit may have 600 changed lines, not 601', () => {
  passes(checkCommit('Add a list', { 'a.txt': lines(600) }));
  fails(checkCommit('Add a list', { 'a.txt': lines(601) }), /too large: 601 lines in 1 file/);
});

test('A commit may have 20 files, not 21', () => {
  const files = (number) =>
    Object.fromEntries(Array.from({ length: number }, (_, i) => [`${i}.txt`, 'x\n']));
  passes(checkCommit('Add files', files(20)));
  fails(checkCommit('Add files', files(21)), /21 files/);
});

test('A commit that cannot be split gives a reason', () => {
  const files = { 'a.txt': lines(900) };
  passes(checkCommit('Rename a module\n\nLarge-commit: a rename, no change in behavior', files));
  fails(checkCommit('Rename a module\n\nLarge-commit: big', files), /too large/);
});

test('A renamed file counts only the lines that changed inside it', () => {
  commit('Add a file', { 'old.txt': lines(900) });
  git('mv', 'old.txt', 'new.txt');
  const result = checkCommit('Rename the file', { 'new.txt': `${lines(900)}one more\n` });
  passes(result);
  assert.doesNotMatch(result.text, /Large commit/);
});

test('Generated files, lock files and deleted files do not count', () => {
  commit('Add a file', { 'old.txt': lines(900) });
  rmSync(join(folder, 'old.txt'));
  passes(
    checkCommit('Regenerate the client', {
      'Sources/EchnoAPI/Generated/Types.swift': lines(5000),
      'Sources/EchnoAPI/openapi.json': lines(5000),
      'Package.resolved': lines(900),
      [PROJECT]: lines(900),
    }),
  );
  fails(checkCommit('Edit it', { 'Sources/EchnoKit/Types.swift': lines(5000) }), /too large/);
});

test('The first line says what the commit does', () => {
  passes(checkCommit('Add a store for the unread count'));
  passes(checkCommit('Revert "Add a store for the unread count"'));
  passes(checkCommit('fixup! Add a store for the unread count'));
  fails(checkCommit('feat: add a store'), /starts with a type/);
  fails(checkCommit('fix(home)!: add a store'), /starts with a type/);
  fails(checkCommit('added a store'), /capital letter/);
  fails(checkCommit('Add a store.'), /full stop/);
  passes(checkCommit('A'.repeat(72)));
  fails(checkCommit('A'.repeat(73)), /73 characters/);
});

test('A person may be a co-author, a tool may not', () => {
  const by = (who) => checkCommit(`Add a store\n\nCloses #12\n\nCo-authored-by: ${who}`);
  passes(by('Ada Lovelace <ada@example.com>'));
  passes(by('Claude Monet <claude@example.com>'));
  fails(by('Claude Opus <noreply@anthropic.com>'), /names a tool/);
  fails(by('Copilot <1+Copilot@users.noreply.github.com>'), /names a tool/);
  fails(by('helper[bot] <helper@example.com>'), /names a tool/);
  fails(by('Gemini <gemini@example.com>'), /names a tool/);
});

test('No other line names a tool', () => {
  passes(checkCommit('Add a store\n\nWritten by hand.\n\nCloses #12'));
  fails(checkCommit('Add a store\n\nAssisted-by: A'), /names a tool/);
  fails(checkCommit('Add a store\n\nGenerated with Copilot'), /names a tool/);
});

test('What Git writes into the message for the editor is ignored', () => {
  passes(checkCommit('Add a store\n# Generated with Copilot\n# ------ >8 ------\nfeat: a diff'));
});

test('A pull request is checked commit by commit', () => {
  commit('Add a list', { 'a.txt': lines(400) });
  commit('Test the list\n\nCloses #12', { 'b.txt': lines(200) });
  passes(checkPullRequest('Add a list'));
  fails(checkPullRequest('Generated with Copilot'), /The text names a tool/);
  commit('feat: more', { 'c.txt': lines(1) });
  fails(checkPullRequest(), /starts with a type/);
});

test('A pull request may have 2,500 changed lines, not more', () => {
  for (let i = 0; i < 5; i++) commit(`Add part ${i}`, { [`${i}.txt`]: lines(500) });
  passes(checkPullRequest());
  commit('Add one more line', { 'more.txt': lines(1) });
  fails(checkPullRequest(), /2501 changed lines/);
});

test('A pull request may have 30 commits, not 31', () => {
  for (let i = 0; i < 30; i++) commit(`Add part ${i}`, { [`${i}.txt`]: 'x\n' });
  passes(checkPullRequest());
  commit('Add one more', { 'more.txt': 'x\n' });
  fails(checkPullRequest(), /31 commits/);
});

test('The version changes only in a release of its own', () => {
  const project = 'MARKETING_VERSION = 0.2.0;\n'.repeat(3);
  const changelog = '# Changelog\n\n## [0.2.0] - 2026-01-31\n';

  commit('Prepare version 0.2.0', { [PROJECT]: project });
  fails(checkPullRequest(), /CHANGELOG.md needs the heading/);
  commit('Name it in the changelog', { 'CHANGELOG.md': changelog });
  passes(checkPullRequest());
  commit('Add a feature', { 'a.txt': 'x\n' });
  fails(checkPullRequest(), /only in a release of its own, without a.txt/);
});

test('A version follows the last release and is the same everywhere', () => {
  const changelog = '# Changelog\n\n## [0.2.0] - 2026-01-31\n';
  git('tag', 'v0.2.0');
  commit('Prepare it', { [PROJECT]: 'MARKETING_VERSION = 0.2.0;\n', 'CHANGELOG.md': changelog });
  fails(checkPullRequest(), /0.2.0 does not follow 0.2.0/);
  commit('Forget one', { [PROJECT]: 'MARKETING_VERSION = 0.3.0;\nMARKETING_VERSION = 1.0;\n' });
  fails(checkPullRequest(), /configurations differ: 0.3.0, 1.0/);
});
