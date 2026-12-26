/**
 * Checks commits and pull requests against the rules in CONTRIBUTING.md.
 *
 *   node Scripts/check-commits.mjs commit <message-file>   run by .githooks/commit-msg
 *   node Scripts/check-commits.mjs pr <base> <head>        run by .github/workflows/rules.yml
 *
 * In the second form, the variable PR_TEXT holds title and text of the pull request.
 * Uses only Node's own modules, so there is nothing to install.
 */
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const COMMIT = { aimLines: 300, maxLines: 600, aimFiles: 10, maxFiles: 20 };
const PULL_REQUEST = { aimLines: 1500, maxLines: 2500, maxCommits: 30 };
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

// "Closes #12", "Refs #12", or an issue of another repository: "Refs tornotron/echno-backend#12".
const ISSUE = /\b(close[sd]?|fix(e[sd])?|resolve[sd]?|refs?):? ([\w.-]+\/[\w.-]+)?#\d+/i;

// The only files of a release, see "Versions" in CONTRIBUTING.md.
const PROJECT = 'echno-ios.xcodeproj/project.pbxproj';
const RELEASE_FILES = [PROJECT, 'CHANGELOG.md'];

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

/** Compares two versions such as 0.10.0 and 0.9.1. Returns a positive number if `a` is newer. */
function compareVersions(a, b) {
  const [left, right] = [a, b].map((version) => version.split('.').map(Number));
  return left[0] - right[0] || left[1] - right[1] || left[2] - right[2];
}

/** The different values of MARKETING_VERSION in the Xcode project. There should be only one. */
function versionsAt(ref) {
  const project = git('show', `${ref}:${PROJECT}`);
  const values = [...project.matchAll(/MARKETING_VERSION = "?([^";]+)"?;/g)].map((match) => match[1]);
  return [...new Set(values)].sort();
}

/** The newest release that `ref` contains, or nothing before the first one. */
function lastRelease(ref) {
  const tags = git('tag', '--list', 'v*', '--merged', ref).split('\n');
  const versions = tags.map((tag) => tag.slice(1)).filter((name) => /^\d+\.\d+\.\d+$/.test(name));
  return versions.sort(compareVersions).at(-1);
}

/** Returns what is wrong with a changed version number, or nothing if all is well. */
function judgeVersion(base, head) {
  const start = git('merge-base', base, head).trim();
  const [before, after] = [versionsAt(start), versionsAt(head)];
  if (before.join() === after.join()) return undefined;
  if (after.length !== 1) return `the configurations differ: ${after.join(', ')}`;

  const [version] = after;
  if (!/^\d+\.\d+\.\d+$/.test(version)) return `${version} is not a number such as 0.2.0`;
  const last = lastRelease(start);
  if (last && compareVersions(version, last) <= 0) return `${version} does not follow ${last}`;

  const others = git('diff', '--name-only', `${start}..${head}`)
    .split('\n')
    .filter((path) => path && !RELEASE_FILES.includes(path));
  if (others.length > 0) {
    return `the number changes only in a release of its own, without ${others[0]}`;
  }
  const heading = new RegExp(
    `^## \\[${version.replaceAll('.', '\\.')}\\] - \\d{4}-\\d{2}-\\d{2}$`,
    'm',
  );
  if (!heading.test(git('show', `${head}:CHANGELOG.md`))) {
    return `CHANGELOG.md needs the heading "## [${version}] - <date>"`;
  }
  return undefined;
}

function checkPullRequest(base, head) {
  let ok = true;
  const say = (level, text) => {
    if (level === 'error') ok = false;
    console.log(process.env.GITHUB_ACTIONS ? `::${level}::${text}` : `${level}: ${text}`);
  };

  const files = changedFiles('diff', `${base}...${head}`);
  const lines = sumLines(files);
  const commits = git('rev-list', '--reverse', '--no-merges', `${base}..${head}`)
    .split('\n')
    .filter(Boolean);

  console.log(`Pull request: ${sizeOf(files)}, ${count(commits.length, 'commit')}`);
  for (const file of [...files].sort((a, b) => b.lines - a.lines).slice(0, 10)) {
    console.log(`  ${String(file.lines).padStart(5)}  ${file.path}`);
  }
  if (lines > PULL_REQUEST.maxLines) {
    say('error', `${lines} changed lines. The limit is ${PULL_REQUEST.maxLines}: split it.`);
  } else if (lines > PULL_REQUEST.aimLines) {
    say('warning', `${lines} changed lines. Aim for ${PULL_REQUEST.aimLines} or fewer.`);
  }
  if (commits.length > PULL_REQUEST.maxCommits) {
    say('error', `${commits.length} commits. The limit is ${PULL_REQUEST.maxCommits}: split it.`);
  }

  const messages = [];
  for (const sha of commits) {
    const message = git('show', '--no-patch', '--format=%B', sha).trim();
    messages.push(message);
    const subject = message.split('\n')[0];
    const name = `Commit ${sha.slice(0, 7)}`;
    const size = judgeSize(changedFiles('show', '--format=', sha), message);
    console.log(`${name}: ${size.text}  ${subject}`);

    if (size.level === 'error') say('error', `${name} is too large: ${size.text}`);
    const wrong = judgeSubject(subject);
    if (wrong) say('error', `The first line of ${name} ${wrong}: ${subject}`);
    const tool = findTool(message);
    if (tool) say('error', `${name} names a tool: ${tool.trim()}`);
  }

  if (!messages.some((message) => ISSUE.test(message))) {
    say('warning', 'No commit names an issue. The one that finishes it ends with "Closes #12".');
  }
  const tool = findTool(process.env.PR_TEXT ?? '');
  if (tool) say('error', `The text names a tool: ${tool.trim()}`);

  const problem = judgeVersion(base, head);
  if (problem) say('error', `Version: ${problem}.`);
  return ok;
}

const [mode, ...args] = process.argv.slice(2);
if (mode === 'commit' && args.length === 1) {
  process.exitCode = checkCommit(args[0]) ? 0 : 1;
} else if (mode === 'pr' && args.length === 2) {
  process.exitCode = checkPullRequest(args[0], args[1]) ? 0 : 1;
} else {
  console.error('Usage: check-commits.mjs commit <message-file> | pr <base> <head>');
  process.exitCode = 2;
}
