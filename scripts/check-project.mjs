import assert from "node:assert/strict";
import { access, readFile, readdir } from "node:fs/promises";
import path from "node:path";
import { checkNodeArch, formatNodeArchFindings } from "./check-node-arch.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import { validateLocalMarkdownLinks } from "./lib/markdown.mjs";

const root = REPO_ROOT;
const required = ["AGENTS.md", "README.md"];
for (const file of required) await access(path.join(root, file));
const pkg = JSON.parse(await readFile(path.join(root, "package.json"), "utf8"));
const lock = JSON.parse(await readFile(path.join(root, "package-lock.json"), "utf8"));
for (const field of ["name", "version", "engines", "dependencies", "devDependencies"])
  assert.deepEqual(pkg[field], lock.packages[""][field], "Package/lock root mismatch: " + field);
assert.ok(pkg.engines?.node, "Declare the supported Node range");

async function exists(file) {
  try {
    await access(file);
    return true;
  } catch {
    return false;
  }
}

async function markdown(directory) {
  if (!(await exists(path.join(root, directory)))) return [];
  const files = [];
  for (const item of await readdir(path.join(root, directory), {
    withFileTypes: true,
  })) {
    const file = path.join(directory, item.name);
    if (item.isDirectory()) files.push(...(await markdown(file)));
    else if (item.isFile() && file.endsWith(".md")) files.push(file);
  }
  return files;
}
const optionalRoots = ["CONTRIBUTING.md", "artifacts/README.md"];
const existingOptional = [];
for (const file of optionalRoots) {
  if (await exists(path.join(root, file))) existingOptional.push(file);
}
const files = ["README.md", "AGENTS.md", ...existingOptional, ...(await markdown("docs"))];
const { checkedLinks, failures } = await validateLocalMarkdownLinks({ root, files });
assert.equal(
  failures.length,
  0,
  "Broken local Markdown file links:\n" +
    failures.map((f) => `${f.file}:${f.line} -> ${f.message}`).join("\n"),
);
const nodeArch = checkNodeArch(root);
assert.equal(
  nodeArch.findings.length,
  0,
  "Node architecture violations:\n" + formatNodeArchFindings(nodeArch.findings),
);
console.log(
  "Project checks passed: " +
    files.length +
    " Markdown files, " +
    checkedLinks +
    " file links, " +
    nodeArch.checkedFiles +
    " JS/MJS architecture files, package/lock metadata.",
);
console.log("Remote URLs, runtime behavior and full import analysis are outside this check.");
