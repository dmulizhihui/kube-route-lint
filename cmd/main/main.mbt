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
  let usage = "Usage: kube-route-lint [--json|--sarif] <file.json|-> [more files...]"
  let argv = args()
  if argv.length() == 1 && (argv[0] == "--help" || argv[0] == "-h") {
    println(usage)
    return
  }
  let json = argv.length() > 0 && argv[0] == "--json"
  let sarif = argv.length() > 0 && argv[0] == "--sarif"
  let first = if json || sarif { 1 } else { 0 }
  if first >= argv.length() {
    usage_error(usage)
    return
  }
  let inputs = []
  let mut piped = false
  for i in first..<argv.length() {
    let path = argv[i]
    if path.has_prefix("--") || (path == "-" && piped) {
      usage_error(usage)
      return
    }
    if path == "-" {
      piped = true
    }
    let source = read_file(path)
    if source.is_empty() {
      usage_error(
        "Cannot read \{path} or input is empty (requires Node.js 22.3+)",
      )
      return
    }
    inputs.push((path, source))
  }
  let r = @lint.analyze_files(inputs) catch {
    @lint.InputError(message) => {
      usage_error(message)
      return
    }
  }
  if sarif {
    println(@lint.to_sarif(r).stringify())
  } else if json {
    println(@json.to_json(r).stringify())
  } else {
    for link in r.targets {
      println(
        "\{link.service} \{link.port}/\{link.protocol} -> \{link.workload} \{link.target}",
      )
    }
    for n in r.notes {
      println(
        "note \{n.code} \{n.resource} \{n.source}#\{n.path}  \{n.message}",
      )
    }
    for f in r.findings {
      println("\{f.code} \{f.resource} \{f.source}#\{f.path}  \{f.message}")
    }
    println(
      "\{r.checked} checked, \{r.ignored} ignored, \{r.targets.length()} mappings, \{r.findings.length()} findings",
    )
  }
  if !r.findings.is_empty() {
    set_status(1)
  }
}
