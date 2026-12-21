///|
fn check_backend(
  bundle : Bundle,
  ingress : Resource,
  backend : Json,
  path : String,
  findings : Array[Finding],
) -> Unit {
  // Resource backends are handled by custom controllers, not Services.
  if get(backend, "resource") != @json.null &&
    get(backend, "service") == @json.null {
    return
  }
  let api = get(backend, "service")
  let name = str(api, "name")
  let key = "\{ingress.ns_name}/\{name}"
  if name == "" {
    ingress.report(
      findings, "ING001", path, "Expected a networking.k8s.io/v1 Service backend",
    )
    return
  }
  guard bundle.services.get(key) is Some(service) else {
    ingress.report(
      findings,
      "ING001",
      path + "/service/name",
      "Include Service/\{key} in this namespace or correct the backend name",
    )
    return
  }
  let port_ref = get(api, "port")
  let port_name = str(port_ref, "name")
  let number = get(port_ref, "number")
  let matches = items(service.spec, "ports").filter(port => {
    match number {
      Number(_, ..) => port_name == "" && get(port, "port") == number
      Null => port_name != "" && str(port, "name") == port_name
      _ => false
    }
  })
  if matches.is_empty() {
    ingress.report(
      findings,
      "ING002",
      path + "/service/port",
      "Use an exposed port name or number of Service/\{key}, not its targetPort",
    )
  } else if !matches.any(p => str(p, "protocol", fallback="TCP") == "TCP") {
    ingress.report(
      findings,
      "ING003",
      path + "/service/port",
      "HTTP ingress needs a TCP port on Service/\{key}",
    )
  }
}

///|
fn check_ingress(
  bundle : Bundle,
  ingress : Resource,
  findings : Array[Finding],
) -> Unit {
  let fallback = get(ingress.spec, "defaultBackend")
  if fallback != @json.null {
    check_backend(bundle, ingress, fallback, "/spec/defaultBackend", findings)
  }
  for i, rule in items(ingress.spec, "rules") {
    for j, route in items(get(rule, "http"), "paths") {
      let path = "/spec/rules/\{i}/http/paths/\{j}/backend"
      check_backend(bundle, ingress, get(route, "backend"), path, findings)
    }
  }
}
