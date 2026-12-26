/**
 * Tests check-doc-comments.mjs in a repository of its own: node --test Scripts/check-doc-comments.test.mjs
 *
 * Every rule has code that has to pass and code that has to fail.
 */
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { afterEach, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), 'check-doc-comments.mjs');
// None of the settings, hooks or signatures of whoever runs this.
const ENV = { ...process.env, GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_SYSTEM: '/dev/null' };
for (const name of ['GIT_DIR', 'GIT_INDEX_FILE', 'GITHUB_ACTIONS']) delete ENV[name];

const KIT = 'Sources/EchnoKit/Issue.swift';
const OLD = `/// Counts issues.
public actor Counter {
    public func count(
        in project: Int
    ) -> Int {
        1
    }
}
`;

let folder;
const git = (...args) =>
  execFileSync('git', ['-c', 'user.name=Test', '-c', 'user.email=test@example.com', ...args], {
    cwd: folder,
    env: ENV,
    encoding: 'utf8',
  });

function write(path, text) {
  mkdirSync(dirname(join(folder, path)), { recursive: true });
  writeFileSync(join(folder, path), text);
}

function run(argument = 'base') {
  const result = spawnSync('node', [SCRIPT, argument], { cwd: folder, env: ENV, encoding: 'utf8' });
  return { status: result.status, text: result.stdout + result.stderr };
}

function passes(code, path = 'echno-ios/New.swift') {
  write(path, code);
  const { status, text } = run();
  assert.equal(status, 0, text);
}

function fails(code, reason, path = 'echno-ios/New.swift') {
  write(path, code);
  const { status, text } = run();
  assert.equal(status, 1, `It should have failed:\n${text}`);
  assert.match(text, reason);
}

beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'check-doc-comments-'));
  git('init', '--quiet');
  write(KIT, OLD);
  git('add', '--all');
  git('commit', '--quiet', '--message', 'Start');
  git('branch', 'base');
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

test('A type needs a comment, unless only its own file uses it', () => {
  fails('struct Card: View {}\n', /New\.swift:1 {2}Card has no doc comment/);
  passes('/// A white box with a thin border.\nstruct Card: View {}\n');
  passes('private struct Card: View {}\n');
  passes('/// A white box.\nstruct Card: View {\n    enum Edge {}\n}\n');
});

test('A public function needs one, a property and an init do not', () => {
  const inType = (member) => `/// Loads the issues.\npublic actor Loader {\n    ${member}\n}\n`;
  fails(inType('public func load() {}'), /load has no doc comment/);
  passes(inType('/// Asks once, however often it is called.\n    public func load() {}'));
  passes(inType('func load() {}'));
  passes(inType('public override func load() {}'));
  passes(inType('public let id: Int64'));
  passes(inType('public init(id: Int64) {}'));
});

test('Attributes may stand between the comment and the name', () => {
  passes('/// What Home shows.\n@Observable\n@MainActor\nfinal class HomeModel {}\n');
  fails('@Observable\n@MainActor\nfinal class HomeModel {}\n', /:3 {2}HomeModel has no doc comment/);
});

test('A comment has to say more than the name', () => {
  fails('/// The issue counts.\nstruct IssueCounts {}\n', /IssueCounts only repeats its name/);
  passes('/// How many issues are open.\nstruct IssueCounts {}\n');
  // Nobody asked for a comment here, so a thin one is no reason to stop a pull request.
  passes('/// How the list looks.\nstruct Filters {\n    /// The search.\n    var search = ""\n}\n');
});

test('Old code is left alone until its declaration changes', () => {
  passes(OLD.replace('        1', '        2'), KIT);
  fails(OLD.replace('in project', 'of project'), /Issue\.swift:3 {2}count has no doc comment/, KIT);
});

test('Tests and the generated client are left out', () => {
  passes('struct CounterTests {}\n', 'Tests/EchnoKitTests/CounterTests.swift');
  passes('struct Client {}\n', 'Sources/EchnoAPI/Generated/Client.swift');
});

test('A committed change counts like one that is not committed yet', () => {
  write('echno-ios/New.swift', 'struct Card: View {}\n');
  git('add', '--all');
  git('commit', '--quiet', '--message', 'Add a card');
  assert.equal(run().status, 1);
  assert.equal(run('HEAD').status, 0);
});

test('--all shows the gaps in old code too', () => {
  assert.equal(run().status, 0);
  const { status, text } = run('--all');
  assert.equal(status, 1);
  assert.match(text, /count has no doc comment/);
});
