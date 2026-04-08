#!/usr/bin/env node

// Installs Claude Code hooks that forward events to the Clippy Electron app.
// Run: node install-hooks.mjs

import { readFileSync, writeFileSync, existsSync, mkdirSync } from 'fs';
import { join, dirname } from 'path';
import { homedir } from 'os';
import { fileURLToPath } from 'url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const HOOK_SCRIPT = join(__dirname, 'hook.sh');
const SETTINGS_DIR = join(homedir(), '.claude');
const SETTINGS_FILE = join(SETTINGS_DIR, 'settings.json');

function main() {
  // Ensure .claude directory exists
  if (!existsSync(SETTINGS_DIR)) {
    mkdirSync(SETTINGS_DIR, { recursive: true });
  }

  // Load existing settings or start fresh
  let settings = {};
  if (existsSync(SETTINGS_FILE)) {
    try {
      settings = JSON.parse(readFileSync(SETTINGS_FILE, 'utf-8'));
    } catch {
      console.log('Warning: Could not parse existing settings.json, creating new one');
    }
  }

  if (!settings.hooks) settings.hooks = {};

  const hookEntry = (type) => ({
    matcher: '',
    hooks: [{
      type: 'command',
      command: `CLIPPY_HOOK_TYPE=${type} ${HOOK_SCRIPT}`,
    }],
  });

  const clippyHooks = {
    PreToolUse: [hookEntry('PreToolUse')],
    PostToolUse: [hookEntry('PostToolUse')],
    Stop: [hookEntry('Stop')],
    Notification: [hookEntry('Notification')],
    UserPromptSubmit: [hookEntry('UserPromptSubmit')],
  };

  // Merge with existing hooks (don't overwrite user's other hooks)
  for (const [hookType, newHooks] of Object.entries(clippyHooks)) {
    const existing = settings.hooks[hookType] || [];
    // Remove any previous clippy hooks (check nested hooks format)
    const filtered = existing.filter(h => {
      const cmd = h.command || (h.hooks && h.hooks[0] && h.hooks[0].command) || '';
      return !cmd.includes('hook.sh') && !cmd.includes('CLIPPY_HOOK_TYPE');
    });
    settings.hooks[hookType] = [...filtered, ...newHooks];
  }

  writeFileSync(SETTINGS_FILE, JSON.stringify(settings, null, 2) + '\n');
  console.log(`Clippy hooks installed in ${SETTINGS_FILE}`);
  console.log('\nHook types configured:');
  for (const type of Object.keys(clippyHooks)) {
    console.log(`  - ${type}`);
  }
  console.log('\nStart the Clippy app with: npm start');
  console.log('Then use Claude Code normally \u2014 Clippy will react to what Claude does!');
}

main();
