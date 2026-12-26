/**
 * Checks a commit against the rules in CONTRIBUTING.md.
 *
 *   node Scripts/check-commits.mjs commit <message-file>   run by .githooks/commit-msg
 *
 * Uses only Node's own modules, so there is nothing to install.
 */
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const COMMIT = { aimLines: 300, maxLines: 600, aimFiles: 10, maxFiles: 20 };
const MAX_SUBJECT = 72;

// Nobody reads these line by line. Deleted files are left out in changedFiles().
const NOT_COUNTED = [
  /(^|\/)Package\.resolved$/,
  /(^|\/)project\.pbxproj$/,
  /^Sources\/EchnoAPI\/(Generated\/|openapi\.json$)/,
];

// Lines that name the tool that wrote the change. A person may be a co-author, also one called
// Claude. So in such a line, a tool is known by its address, or by having no other name.
const TOOL = [
  /^\s*(assisted-by|generated-by|claude-session)\s*:/i,
  /^\s*co-authored-by\s*:.*(\[bot\]|copilot|@(anthropic|openai|cursor)\.com)/i,
  /^\s*co-authored-by\s*:\s*(claude|codex|cursor|gemini|chatgpt)( code| cli| agent)?\s*(<|$)/i,
  /\b(generated|written|created|made) (with|by)\W+(claude|copilot|codex|cursor|gemini|chatgpt)\b/i,
  /\bclaude\.ai\/code\b/i,
];

const git = (...args) => execFileSync('git', args, { encoding: 'utf8', maxBuffer: 1 << 28 });

/** Lists the files of a diff with their changed lines. A rename counts only the lines that changed. */
function changedFiles(...diffArgs) {
  const fields = git(...diffArgs, '--numstat', '-z', '-M', '--diff-filter=d').split('\0');
  const files = [];
  for (let i = 0; i < fields.length; i++) {
    const match = /^\s*(\d+|-)\t(\d+|-)\t(.*)$/s.exec(fields[i]);
    if (!match) continue;
    const [, added, deleted, name] = match;
    // A rename has an empty name here, followed by the old and the new name.
    const path = name || fields[(i += 2)];
    if (NOT_COUNTED.some((pattern) => pattern.test(path))) continue;
    files.push({ path, lines: (Number(added) || 0) + (Number(deleted) || 0) });
  }
  return files;
}

const sumLines = (files) => files.reduce((sum, file) => sum + file.lines, 0);
const count = (number, word) => `${number} ${word}${number === 1 ? '' : 's'}`;
const sizeOf = (files) => `${count(sumLines(files), 'line')} in ${count(files.length, 'file')}`;

/** Removes what Git adds for the person at the editor: comment lines and the diff of `commit -v`. */
function readMessage(file) {
  const [message] = readFileSync(file, 'utf8').split(/^# -+ >8 -+$/m);
  return message.replace(/^#.*$/gm, '').trim();
}

/** Returns the first line that names a tool, if there is one. */
function findTool(text) {
  return text.split('\n').find((line) => TOOL.some((pattern) => pattern.test(line)));
}

/** Returns what is wrong with the first line of a message, or nothing if all is well. */
function judgeSubject(subject) {
  if (/^(Revert|Reapply) "/.test(subject)) return undefined;
  if (/^[a-z]+(\([^)]*\))?!?: /i.test(subject)) {
    return 'starts with a type such as "feat:". Say what the commit does: "Add a store for …"';
  }
  if (!/^[A-Z0-9"`]/.test(subject)) return 'does not start with a capital letter';
  if (subject.endsWith('.')) return 'ends with a full stop';
  if (subject.length > MAX_SUBJECT) {
    return `has ${subject.length} characters. The limit is ${MAX_SUBJECT}`;
  }
  return undefined;
}

function reasonForLargeCommit(message) {
  return /^Large-commit:\s*(\S.{9,})$/m.exec(message)?.[1];
}

/** @returns {{ level: 'ok' | 'hint' | 'error', text: string }} */
function judgeSize(files, message) {
  const lines = sumLines(files);
  const size = sizeOf(files);
  if (lines > COMMIT.maxLines || files.length > COMMIT.maxFiles) {
    if (reasonForLargeCommit(message)) return { level: 'ok', text: size };
    return {
      level: 'error',
      text: `${size}. The limit is ${COMMIT.maxLines} lines and ${COMMIT.maxFiles} files.`,
    };
  }
  if (lines > COMMIT.aimLines || files.length > COMMIT.aimFiles) {
    return {
      level: 'hint',
      text: `${size}. Aim for ${COMMIT.aimLines} lines and ${COMMIT.aimFiles} files.`,
    };
  }
  return { level: 'ok', text: size };
}

/** Merges and reverts repeat changes that were already checked, so their size does not matter. */
function repeatsOldChanges() {
  return ['MERGE_HEAD', 'REVERT_HEAD'].some((ref) => {
    try {
      git('rev-parse', '--quiet', '--verify', ref);
      return true;
    } catch {
      return false;
    }
  });
}

function checkCommit(messageFile) {
  const message = readMessage(messageFile);
  // Git stops an empty message itself.
  if (!message) return true;

  const tool = findTool(message);
  if (tool) {
    console.error(`This message names a tool: ${tool.trim()}`);
    console.error('Remove the line. Only people can be co-authors.');
    return false;
  }
  if (repeatsOldChanges()) return true;

  // A fixup is folded into another commit before anybody else sees it.
  const subject = message.split('\n')[0];
  const wrong = /^(fixup|squash|amend)! /.test(subject) ? undefined : judgeSubject(subject);
  if (wrong) {
    console.error(`The first line ${wrong}.`);
    console.error(`  ${subject}`);
    return false;
  }

  const result = judgeSize(changedFiles('diff', '--cached'), message);
  if (result.level === 'hint') console.log(`Large commit: ${result.text}`);
  if (result.level === 'error') {
    console.error(`This commit is too large: ${result.text}`);
    console.error('Split it, for example with "git restore --staged <file>" or "git add -p".');
    console.error('If it cannot be split, such as a rename, add a line to the message:');
    console.error('Large-commit: <why it has to be this large>');
  }
  return result.level !== 'error';
}

const [mode, ...args] = process.argv.slice(2);
if (mode === 'commit' && args.length === 1) {
  process.exitCode = checkCommit(args[0]) ? 0 : 1;
} else {
  console.error('Usage: check-commits.mjs commit <message-file>');
  process.exitCode = 2;
}
