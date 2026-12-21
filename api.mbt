///|
/// Report a broken link once at its source, even if several paths consume it.
#derive(ToJson)
pub struct Report {
  checked : Int32
  ignored : Int32
  findings : Array[Finding]
  notes : Array[Finding]
  targets : Array[Target]
}

///|
/// Analyze an offline bundle of Kubernetes JSON resources.
pub fn analyze(input : String) -> Report raise InputError {
  analyze_files([("", input)])
}

///|
/// Cross-check named documents together while retaining per-document JSON Pointers.
pub fn analyze_files(
  inputs : Array[(String, String)],
) -> Report raise InputError {
  let bundle = parse_bundle(inputs)
  let findings = []
  check_controllers(bundle, findings)
  for ingress in bundle.ingresses {
    check_ingress(bundle, ingress, findings)
  }
  let targets = []
  let notes = []
  check_route_owners(bundle, notes)
  for _, service in bundle.services {
    check_service(bundle, service, findings, targets, notes)
  }
  {
    notes,
    targets,
    checked: bundle.seen.length(),
    ignored: bundle.ignored,
    findings,
  }
}
