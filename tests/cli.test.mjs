// Exercise the compiled command without shell-specific pipeline behavior.
import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const cwd = fileURLToPath(new URL("../", import.meta.url));
const main = "_build/js/release/build/cmd/main/main.js";
function run(args, input = "") {
  return spawnSync(process.execPath, [main, ...args], {
    cwd,
    encoding: "utf8",
    input,
  });
}

test("working bundle reports two destinations in the human-readable output", () => {
  const result = run(["examples/working.json"]);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /cart-blue 8080/);
  assert.match(result.stdout, /cart-green 8081/);
  assert.match(result.stdout, /4 checked, 0 ignored, 2 mappings, 0 findings/);
});

test("broken bundle yields actionable pointers and preserves the working mapping", () => {
  const input = readFileSync(new URL("../examples/broken.json", import.meta.url));
  const result = run(["--json", "-"], input);
  assert.equal(result.status, 1, result.stderr);
  assert.equal(result.stderr, "");
  const report = JSON.parse(result.stdout);
  assert.deepEqual(report.findings.map(f => f.code), ["ING002", "SVC002"]);
  const bundle = JSON.parse(input);
  const pointed = report.findings.map(f =>
    f.path.slice(1).split("/").reduce((object, key) => object[key], bundle)
  );
  assert.deepEqual(pointed, [{ number: 8080 }, "http"]);
  assert.equal(report.targets.length, 1);
  assert.equal(report.targets[0].workload, "Deployment/checkout/cart-blue");
});

test("invalid input and usage return 2 with no report or input text on stdout", () => {
  for (const args of [[], ["--unknown"], ["not-found.json"], ["--json", "-"]]) {
    const result = run(args, '{"invalid":"DO_NOT_ECHO"');
    assert.equal(result.status, 2);
    assert.equal(result.stdout, "");
    assert.ok(result.stderr.trim());
    assert.doesNotMatch(result.stderr, /DO_NOT_ECHO/);
  }
});

test("fixing precisely the two reported fields restores both targets", () => {
  const input = JSON.parse(readFileSync(new URL("../examples/broken.json", import.meta.url)));
  input.items[0].spec.rules[0].http.paths[0].backend.service.port = { name: "web" };
  input.items[3].spec.template.spec.containers[0].ports[0].name = "http";
  const result = run(["--json", "-"], JSON.stringify(input));
  assert.equal(result.status, 0, result.stderr);
  const report = JSON.parse(result.stdout);
  assert.deepEqual(report.findings, []);
  assert.deepEqual(report.targets.map(t => t.target), [8080, 8081]);
});

test("a separately rendered Ingress can reference a Service from another file", () => {
  const edge = {kind: "Ingress",metadata:{name:"extra", namespace:"checkout"},
    spec:{defaultBackend:{service:{name:"cart",port:{name:"web"}}}}};
  const valid = run(["--json", "-", "examples/working.json"], JSON.stringify(edge));
  assert.equal(valid.status, 0);
  assert.equal(JSON.parse(valid.stdout).checked, 5);
  edge.spec.defaultBackend.service.port.name = "wrong";
  const invalid = run(["--json", "examples/working.json", "-"], JSON.stringify(edge));
  assert.equal(invalid.status, 1);
  const problem = JSON.parse(invalid.stdout).findings[0];
  assert.equal(problem.source, "-");
  assert.equal(problem.path, "/spec/defaultBackend/service/port");
});

test("cross-file resource collisions fail before diagnostics", () => {
  const result = run(["examples/working.json", "examples/broken.json"]);
  assert.equal(result.status, 2);
  assert.match(result.stderr, /broken[.]json.*duplicates/);
  assert.equal(result.stdout, "");
});

test("SARIF preserves field identity, severity and CLI failure behavior", () => {
  const result = run(["--sarif", "examples/broken.json"]);
  assert.equal(result.status, 1);
  const doc = JSON.parse(result.stdout);
  assert.equal(doc.version, "2.1.0");
  const report = doc.runs[0];
  assert.equal(report.tool.driver.name, "Kube Route Lint");
  assert.deepEqual(report.results.map(x => x.ruleId), ["ING002", "SVC002"]);
  const entry = report.results[1];
  assert.equal(entry.level, "error");
  assert.equal(entry.locations[0].logicalLocations[0].name, "Service/checkout/cart");
  assert.equal(entry.properties.source, "examples/broken.json");
  assert.equal(entry.properties.pointer, "/items/1/spec/ports/0/targetPort");
});

test("SARIF emits advisory-only results without rejecting the release", () => {
  const result = run(["--sarif", "-"], JSON.stringify({
    kind: "Service", metadata: {name: "db"}, spec: {ports: [{port: 5432}]}
  }));
  assert.equal(result.status, 0);
  const entry = JSON.parse(result.stdout).runs[0].results[0];
  assert.equal(entry.level, "note");
  assert.equal(entry.ruleId, "EXT002");
});
