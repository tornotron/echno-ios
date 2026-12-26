/**
 * Finds missing and useless doc comments in what you changed. The rules are in CONTRIBUTING.md.
 *
 *   node Scripts/check-doc-comments.mjs [base]   changes since `base`, normally origin/development
 *   node Scripts/check-doc-comments.mjs --all    everything there is, also in old code
 *
 * It counts only if the change touches the start of the declaration, or its comment. So a small fix
 * in an old file does not mean writing comments for all of it.
 * Uses only Node's own modules, so there is nothing to install.
 */
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

// Not the generated client, and not the tests: their names are sentences already.
const CODE = ['--', 'Sources/EchnoKit/*.swift', 'echno-ios/*.swift'];

const ATTRIBUTES = String.raw`(?:@\w+(?:\([^)]*\))?\s+)*`;
const MODIFIERS = String.raw`((?:(?:public|package|open|internal|private|fileprivate|final|static|class|nonisolated|indirect|mutating|override)(?:\(\w+\))?\s+)*)`;
const KINDS = 'struct|class|actor|enum|protocol|typealias|func';
const DECLARATION = new RegExp(`^(\\s*)${ATTRIBUTES}${MODIFIERS}(${KINDS})\\s+(\\w+)`);

// Words that say nothing about the name below them.
const FILLERS = new Set(
  'a an the of in for to and or this that these is are get gets return returns set sets struct class actor enum protocol type function view store service'.split(' '),
);

const git = (...args) =>
  execFileSync('git', ['-c', 'core.quotePath=false', ...args], { encoding: 'utf8', maxBuffer: 1 << 28 });

/** Splits a text or a name into words without their endings: "IssueCounts" is "issue" and "count". */
const wordsOf = (text) =>
  (text.match(/[A-Z]+(?=[A-Z][a-z])|[A-Z]?[a-z]+|[A-Z]+|\d+/g) ?? [])
    .map((word) => word.toLowerCase())
    .filter((word) => !FILLERS.has(word))
    .map((word) => word.replace(/(ies|es|s|ed|ing)$/, ''));

/** Tells whether the comment has no word that is not in the name already. */
function onlyRepeats(name, comment) {
  const inName = new Set(wordsOf(name));
  return wordsOf(comment).every((word) => inName.has(word));
}

/** A type that others can use, or a public function. For everything else, the review decides. */
function needsComment(indent, modifiers, kind) {
  if (/\b(private|fileprivate|override)\b/.test(modifiers)) return false;
  if (/\b(public|open)\b/.test(modifiers)) return true;
  return kind !== 'func' && indent === '';
}

/** Lists what is wrong in one file: the lines it is about, and the sentence for the author. */
function findProblems(source) {
  const lines = source.split('\n');
  const problems = [];
  lines.forEach((line, i) => {
    const [, indent, modifiers, kind, name] = DECLARATION.exec(line) ?? [];
    if (!name || !needsComment(indent, modifiers, kind)) return;

    let first = i;
    while (/^\s*@/.test(lines[first - 1] ?? '')) first--;
    // A list of parameters can go on for some lines.
    let last = i;
    const open = () => {
      const text = lines.slice(i, last + 1).join('');
      return text.split('(').length > text.split(')').length;
    };
    while (open() && last + 1 < lines.length) last++;

    let start = first;
    while (/^\s*\/\/\//.test(lines[start - 1] ?? '')) start--;
    const comment = lines.slice(start, first).map((text) => text.trim().slice(3)).join(' ');

    if (comment && !onlyRepeats(name, comment)) return;
    const text = comment ? `The comment of ${name} only repeats its name` : `${name} has no doc comment`;
    problems.push({ from: start + 1, line: i + 1, to: last + 1, text });
  });
  return problems;
}

/** Returns the numbers of the changed lines for every file. A file that is new to Git has none. */
function changedLines(base) {
  const files = new Map();
  const start = git('merge-base', base, 'HEAD').trim();
  let file;
  for (const line of git('diff', '--unified=0', '--diff-filter=d', start, ...CODE).split('\n')) {
    if (line.startsWith('+++ b/')) files.set((file = line.slice(6)), new Set());
    const [, first, length = '1'] = /^@@ -\S+ \+(\d+)(?:,(\d+))? @@/.exec(line) ?? [];
    for (let i = 0; first && i < Number(length); i++) files.get(file).add(Number(first) + i);
  }
  for (const name of list('--others', '--exclude-standard')) files.set(name, undefined);
  return files;
}

const list = (...options) => git('ls-files', ...options, ...CODE).split('\n').filter(Boolean);

function isTouched(lines, { from, to }) {
  if (!lines) return true;
  return [...lines].some((line) => line >= from && line <= to);
}

function main(argument) {
  const files =
    argument === '--all' ? new Map(list().map((name) => [name, undefined])) : changedLines(argument);
  let count = 0;
  for (const [file, lines] of files) {
    for (const problem of findProblems(readFileSync(file, 'utf8'))) {
      if (!isTouched(lines, problem)) continue;
      count++;
      console.log(
        process.env.GITHUB_ACTIONS
          ? `::error file=${file},line=${problem.line}::${problem.text}`
          : `${file}:${problem.line}  ${problem.text}`,
      );
    }
  }
  console.log(`Swift files: ${files.size}. Doc comments to write or correct: ${count}`);
  process.exitCode = count ? 1 : 0;
}

main(process.argv[2] ?? 'origin/development');
