///|
extern "js" fn args() -> FixedArray[String] =
  #| () => process.argv.slice(2)

///|
extern "js" fn read_file(path : String) -> String =
  #| (path) => {
  #|   try {
  #|     return process.getBuiltinModule("node:fs").readFileSync(path === "-" ? 0 : path, "utf8");
  #|   } catch {
  #|     return "";
  #|   }
  #| }

///|
extern "js" fn set_status(code : Int32) -> Unit =
  #| (code) => { process.exitCode = code }

///|
extern "js" fn usage_error(message : String) -> Unit =
  #| (message) => { console.error(message); process.exitCode = 2 }

///|
fn main {
  let usage = "Usage: kube-route-lint [--json] <file.json|->"
  let (path, json) = match args() {
    ["--help"] | ["-h"] => {
      println(usage)
      return
    }
    [file] if !file.has_prefix("--") => (file, false)
    ["--json", file] => (file, true)
    _ => {
      usage_error(usage)
      return
    }
  }
  let source = read_file(path)
  if source.is_empty() {
    usage_error(
      "Cannot read the input or the file is empty (requires Node.js 22.3+)",
    )
    return
  }
  let r = @lint.analyze(source) catch {
    @lint.InputError(message) => {
      usage_error(message)
      return
    }
  }
  if json {
    println(@json.to_json(r).stringify())
  } else {
    for link in r.targets {
      println(
        "\{link.service} \{link.port}/\{link.protocol} -> \{link.workload} \{link.target}",
      )
    }
    for n in r.notes {
      println("note \{n.code} \{n.resource} \{n.path}  \{n.message}")
    }
    for f in r.findings {
      println("\{f.code} \{f.resource} \{f.path}  \{f.message}")
    }
    println(
      "\{r.checked} checked, \{r.ignored} ignored, \{r.targets.length()} mappings, \{r.findings.length()} findings",
    )
  }
  if !r.findings.is_empty() {
    set_status(1)
  }
}
