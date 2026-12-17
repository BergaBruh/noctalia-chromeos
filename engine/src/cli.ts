#!/usr/bin/env node
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  applyTheme,
  compileThemeToDir,
  listPresets,
  validateThemeFileEndToEnd,
} from "./compile.ts";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..", "..");
const DEFAULT_PRESETS_DIR = path.join(REPO_ROOT, "presets");

function printUsage(): void {
  const usage = [
    "Usage:",
    "  node engine/src/cli.ts compile <theme.json> --out-dir <dir>",
    "  node engine/src/cli.ts apply <theme.json> [--config-home <dir>] [--state-home <dir>] [--niri-out <file>] [--no-reload]",
    "  node engine/src/cli.ts validate <theme.json>",
    "  node engine/src/cli.ts presets [--dir <presets-dir>]",
  ].join("\n");
  process.stderr.write(usage + "\n");
}

function parseFlags(args: readonly string[]): {
  positional: string[];
  flags: Map<string, string | boolean>;
} {
  const positional: string[] = [];
  const flags = new Map<string, string | boolean>();
  for (let i = 0; i < args.length; i++) {
    const token = args[i];
    if (token.startsWith("--")) {
      const eqIdx = token.indexOf("=");
      if (eqIdx !== -1) {
        flags.set(token.slice(2, eqIdx), token.slice(eqIdx + 1));
      } else if (token === "--no-reload" || token === "--help") {
        flags.set(token.slice(2), true);
      } else {
        const next = args[i + 1];
        if (next === undefined || next.startsWith("--")) {
          throw new Error(`Missing value for flag ${token}`);
        }
        flags.set(token.slice(2), next);
        i++;
      }
    } else {
      positional.push(token);
    }
  }
  return { positional, flags };
}

function getStringFlag(flags: Map<string, string | boolean>, name: string): string | undefined {
  const val = flags.get(name);
  return typeof val === "string" ? val : undefined;
}

function main(): void {
  const [command, ...rest] = process.argv.slice(2);
  if (!command || command === "-h" || command === "--help") {
    printUsage();
    process.exit(command ? 0 : 1);
  }

  const { positional, flags } = parseFlags(rest);

  if (command === "compile") {
    const themePath = positional[0];
    const outDir = getStringFlag(flags, "out-dir");
    if (!themePath || !outDir) {
      throw new Error("compile requires <theme.json> and --out-dir <dir>");
    }
    const result = compileThemeToDir(themePath, outDir);
    process.stdout.write(
      JSON.stringify(
        {
          status: "ok",
          outDir: result.outDir,
          files: result.files,
        },
        null,
        2,
      ) + "\n",
    );
    return;
  }

  if (command === "apply") {
    const themePath = positional[0];
    if (!themePath) {
      throw new Error("apply requires <theme.json>");
    }
    const result = applyTheme(themePath, {
      configHome: getStringFlag(flags, "config-home"),
      stateHome: getStringFlag(flags, "state-home"),
      niriOut: getStringFlag(flags, "niri-out"),
      noReload: flags.get("no-reload") === true,
    });
    process.stdout.write(JSON.stringify({ status: "ok", ...result }, null, 2) + "\n");
    return;
  }

  if (command === "validate") {
    const themePath = positional[0];
    if (!themePath) {
      throw new Error("validate requires <theme.json>");
    }
    const result = validateThemeFileEndToEnd(themePath);
    process.stdout.write(JSON.stringify(result, null, 2) + "\n");
    if (!result.noctalia.ok) {
      process.exit(1);
    }
    return;
  }

  if (command === "presets") {
    const dir = getStringFlag(flags, "dir") ?? DEFAULT_PRESETS_DIR;
    const items = listPresets(dir);
    process.stdout.write(JSON.stringify(items, null, 2) + "\n");
    return;
  }

  throw new Error(`Unknown command: "${command}"`);
}

try {
  main();
} catch (err: unknown) {
  const message = err instanceof Error ? err.message : String(err);
  process.stderr.write(`Error: ${message}\n`);
  process.exit(1);
}
