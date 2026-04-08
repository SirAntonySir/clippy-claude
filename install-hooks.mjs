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

  const hookCommand = (type) => `CLIPPY_HOOK_TYPE=${type} ${HOOK_SCRIPT}`;

  const clippyHooks = {
    PreToolUse: [{
      matcher: '',
      command: hookCommand('PreToolUse'),
    }],
    PostToolUse: [{
      matcher: '',
      command: hookCommand('PostToolUse'),
    }],
    Stop: [{
      matcher: '',
      command: hookCommand('Stop'),
    }],
    Notification: [{
      matcher: '',
      command: hookCommand('Notification'),
    }],
    UserPromptSubmit: [{
      matcher: '',
      command: hookCommand('UserPromptSubmit'),
    }],
  };

  // Merge with existing hooks (don't overwrite user's other hooks)
  for (const [hookType, newHooks] of Object.entries(clippyHooks)) {
    const existing = settings.hooks[hookType] || [];
    // Remove any previous clippy hooks
    const filtered = existing.filter(h => !h.command.includes('hook.sh') && !h.command.includes('CLIPPY_HOOK_TYPE'));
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
