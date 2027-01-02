import assert from "node:assert/strict";
import test from "node:test";
import {
  listFormalConfigs,
  loadFormalConfigs,
  renderFormalConfig,
  renderFormalConfigByName,
  resolveFormalConfig,
} from "./formal-configs.ts";

test("loadFormalConfigs loads all 12 models and 128 configs cleanly", (): void => {
  const catalog = loadFormalConfigs();
  assert.equal(Object.keys(catalog).length, 12);
  const all = listFormalConfigs(catalog);
  assert.equal(all.length, 128);
  assert.equal(new Set(all.map((item) => item.cfgName)).size, 128);
  for (const item of all) {
    assert.match(item.text, /^SPECIFICATION \S+\nCONSTANTS\n/);
    assert.ok(item.text.endsWith("\n"), item.cfgName);
  }
});

test("renderFormalConfig applies overrides in key order and handles deletions and additions", (): void => {
  const rendered = renderFormalConfig(
    {
      spec: "Demo.tla",
      specification: "Spec",
      constants: { Alpha: "TRUE", Beta: "2", Gamma: "FALSE" },
      constraint: "Bounded",
      configs: {},
    },
    {
      overrides: { Beta: "3", Gamma: null, Delta: "TRUE" },
      invariants: ["TypeOK", "Safe"],
      properties: ["Live"],
    },
  );
  assert.equal(
    rendered,
    [
      "SPECIFICATION Spec",
      "CONSTANTS",
      "  Alpha = TRUE",
      "  Beta = 3",
      "  Delta = TRUE",
      "CONSTRAINT Bounded",
      "INVARIANTS TypeOK Safe",
      "PROPERTIES Live",
      "",
    ].join("\n"),
  );
});

test("resolveFormalConfig and renderFormalConfigByName resolve known configs and reject unknown", (): void => {
  const found = resolveFormalConfig("today-store.cfg");
  assert.ok(found);
  assert.equal(found.modelId, "run-always-ends");
  assert.equal(found.spec, "RunFlow.tla");
  assert.match(found.text, /PROPERTIES LaunchLands WardenGoneOpens/);
  assert.equal(renderFormalConfigByName("today-store.cfg"), found.text);
  assert.equal(resolveFormalConfig("does-not-exist.cfg"), null);
  assert.throws(() => renderFormalConfigByName("does-not-exist.cfg"), /unknown formal config/);
});
