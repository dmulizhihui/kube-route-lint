///|
/// Report a broken link once at its source, even if several paths consume it.
#derive(ToJson)
pub struct Report {
  checked : Int32
  ignored : Int32
  findings : Array[Finding]
  targets : Array[Target]
}

///|
/// Analyze an offline bundle of Kubernetes JSON resources.
pub fn analyze(input : String) -> Report raise InputError {
  let bundle = parse_bundle(input)
  let findings = []
  check_controllers(bundle, findings)
  for ingress in bundle.ingresses {
    check_ingress(bundle, ingress, findings)
  }
  let targets = []
  for _, service in bundle.services {
    check_service(bundle, service, findings, targets)
  }
  { targets, checked: bundle.seen.length(), ignored: bundle.ignored, findings, }
}
