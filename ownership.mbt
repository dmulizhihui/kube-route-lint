///|
/// Compare resolved destinations: two claims on the same path may use a
/// number and a name for the very same Service port.
fn destination(bundle : Bundle, ingress : Resource, route : Json) -> String? {
  let api = get(get(route, "backend"), "service")
  let name = str(api, "name")
  let key = "\{ingress.ns_name}/\{name}"
  guard bundle.services.get(key) is Some(service) else { return None }
  let reference = get(api, "port")
  let selector = str(reference, "name")
  let number = as_port(get(reference, "number"))
  for port in items(service.spec, "ports") {
    if str(port, "protocol", fallback="TCP") != "TCP" {
      continue
    }
    guard as_port(get(port, "port")) is Some(n) else { continue }
    if number == Some(n) || (selector != "" && str(port, "name") == selector) {
      return Some("\{key}:\{n}")
    }
  }
  None
}

///|
/// Controller behavior varies (in particular during a canary handover).
/// Report conflicting exact claims for review without choosing a winner.
fn check_route_owners(bundle : Bundle, notes : Array[Finding]) -> Unit {
  let owners : Map[(String, String, String, String), (String, String)] = Map([])
  for ingress in bundle.ingresses {
    let annotations = get(ingress.metadata, "annotations")
    let controller = str(
      ingress.spec,
      "ingressClassName",
      fallback=str(annotations, "kubernetes.io/ingress.class"),
    )
    for i, rule in items(ingress.spec, "rules") {
      for j, route in items(get(rule, "http"), "paths") {
        guard destination(bundle, ingress, route) is Some(dest) else {
          continue
        }
        let key = (
          controller,
          str(rule, "host"),
          str(route, "path"),
          str(route, "pathType"),
        )
        match owners.get(key) {
          None => owners[key] = (ingress.id(), dest)
          Some((first, prior)) if prior != dest =>
            ingress.report(
              notes,
              "ING004",
              "/spec/rules/\{i}/http/paths/\{j}",
              "This route points to \{dest} but \{first} uses \{prior} for the same class, host and path. Verify split routing or remove the conflicting claim",
            )
          _ => ()
        }
      }
    }
  }
}
