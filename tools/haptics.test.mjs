// Keeps haptics designed in one place as the game grows (see HAPTICS.md):
// - only the central service touches platform haptic APIs,
// - every event in the vocabulary is documented,
// - the document's Status column says truthfully which events the app uses.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const serviceDir = join(root, 'ios', 'PuzzleUniverse', 'Haptics') + sep;
const watchServiceDir = join(root, 'ios', 'LogiverseWatch', 'Haptics') + sep;
const vocabularyFile = join(root, 'PuzzleCore', 'Sources', 'PuzzleCore', 'Haptics.swift');
const doc = readFileSync(join(root, 'HAPTICS.md'), 'utf8');

function swiftFiles(dir) {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return name.startsWith('.') ? [] : swiftFiles(path);
    return name.endsWith('.swift') ? [path] : [];
  });
}

const stripComments = (src) => src.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');

// Direct platform haptic APIs. Add new ones here as the platforms grow.
const forbidden = [
  /\bWKInterfaceDevice\b/,
  /\bUI(Impact|Selection|Notification)?FeedbackGenerator\b/,
  /\bUICanvasFeedbackGenerator\b/,
  /\bCHHaptic\w*/,
  /\.sensoryFeedback\s*\(/,
  /\bAudioServicesPlay(Alert|System)Sound\b/,
  /\bkSystemSoundID_Vibrate\b/,
];

// The vocabulary file also declares tiers, weights and notification kinds; the events are
// the cases of `HapticEvent`, which come first and end before `HapticTier`.
const eventBlock = readFileSync(vocabularyFile, 'utf8').split('public enum HapticEvent')[1].split('public enum HapticTier')[0];
const eventNames = [...eventBlock.matchAll(/^\s*case (\w+)$/gm)].map((m) => m[1]);

const appFiles = swiftFiles(join(root, 'ios')).concat(swiftFiles(join(root, 'PuzzleCore')));

test('only the haptics service calls platform haptic APIs', () => {
  const offenders = [];
  for (const file of appFiles) {
    if (file.startsWith(serviceDir) || file.startsWith(watchServiceDir)) continue;
    const src = stripComments(readFileSync(file, 'utf8'));
    for (const pattern of forbidden) {
      if (pattern.test(src)) offenders.push(`${relative(root, file)} uses ${pattern}`);
    }
  }
  assert.deepEqual(offenders, [], 'Play a HapticEvent through Haptics instead (see HAPTICS.md)');
});

test('the vocabulary is parsed', () => {
  assert.ok(eventNames.length >= 10, `found ${eventNames.length} events`);
  assert.ok(eventNames.includes('solved') && eventNames.includes('select'));
});

test('every haptic event is documented in HAPTICS.md', () => {
  const missing = eventNames.filter((name) => !doc.includes(`| \`${name}\` |`));
  assert.deepEqual(missing, [], 'Add a row to the vocabulary table in HAPTICS.md');
});

test('HAPTICS.md says which events the app uses and which are reserved', () => {
  const app = swiftFiles(join(root, 'ios', 'PuzzleUniverse'))
    .filter((file) => !file.startsWith(serviceDir))
    .map((file) => stripComments(readFileSync(file, 'utf8')))
    .join('\n');
  const wrong = [];
  for (const name of eventNames) {
    const row = doc.split('\n').find((line) => line.startsWith(`| \`${name}\` |`)) ?? '';
    const status = row.split('|').at(-2)?.trim() ?? '';
    const used = new RegExp(`\\.${name}\\b(?!\\s*\\()`).test(app);
    if (used && status === 'Reserved') wrong.push(`${name} is used now: update its Status`);
    if (!used && status !== 'Reserved') wrong.push(`${name} isn't used: mark it Reserved or wire it up`);
  }
  assert.deepEqual(wrong, []);
});
