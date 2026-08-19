#!/usr/bin/env node

/**
 * Build script to create a Node.js Single Executable Application (SEA)
 * for the Xio sidecar.
 *
 * Prerequisites:
 * - Node 20+ (for SEA support)
 * - esbuild (devDependency)
 * - postject: npm install -g postject
 *
 * Usage: node build-sea.mjs
 */

import { execSync } from "child_process";
import { writeFileSync, mkdirSync, existsSync, copyFileSync } from "fs";
import { join, dirname } from "path";
import { fileURLToPath } from "url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const distDir = join(__dirname, "dist");

// Ensure dist directory exists
mkdirSync(distDir, { recursive: true });

console.log("Step 1: Bundling with esbuild...");
execSync(
  "npx esbuild build/index.js --bundle --platform=node --outfile=dist/bundle.cjs --format=cjs --external:@guidepup/guidepup --external:playwright",
  { cwd: __dirname, stdio: "inherit" }
);

console.log("Step 2: Creating SEA config...");
const seaConfig = {
  main: join(distDir, "bundle.cjs"),
  output: join(distDir, "sea-prep.blob"),
  disableExperimentalSEAWarning: true,
};
writeFileSync(join(distDir, "sea-config.json"), JSON.stringify(seaConfig, null, 2));

console.log("Step 3: Generating SEA blob...");
execSync(`node --experimental-sea-config ${join(distDir, "sea-config.json")}`, {
  cwd: __dirname,
  stdio: "inherit",
});

console.log("Step 4: Copying Node binary...");
const sidecarPath = join(distDir, "xio-sidecar");
copyFileSync(process.execPath, sidecarPath);

console.log("Step 5: Removing existing signature...");
try {
  execSync(`codesign --remove-signature "${sidecarPath}"`, { stdio: "inherit" });
} catch {
  // May fail if no existing signature, that's fine
}

console.log("Step 6: Injecting SEA blob...");
execSync(
  `npx postject "${sidecarPath}" NODE_SEA_BLOB "${join(distDir, "sea-prep.blob")}" ` +
    `--sentinel-fuse NODE_SEA_FUSE_fce680ab2cc467b6e072b8b5df1996b2 ` +
    `--macho-segment-name NODE_SEA`,
  { cwd: __dirname, stdio: "inherit" }
);

console.log("Step 7: Re-signing binary...");
execSync(`codesign --sign - "${sidecarPath}"`, { stdio: "inherit" });

console.log(`\nSEA binary created at: ${sidecarPath}`);
console.log(
  "Note: Playwright browsers must be installed separately on the target machine."
);
