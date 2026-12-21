///|
/// One Service port mapped to one workload. Numeric targets are declarations,
/// not observations that a process really listens at the declared port.
#derive(ToJson)
pub struct Target {
  service : String
  port : Int32
  protocol : String
  workload : String
  target : Int32
}

///|
fn labels_match(selector : Map[String, Json], backend : Resource) -> Bool {
  let meta = if backend.kind == "Pod" {
    backend.metadata
  } else {
    get(get(backend.spec, "template"), "metadata")
  }
  guard get(meta, "labels") is Object(labels) else { return false }
  for key, value in selector {
    if labels.get(key) != Some(value) {
      return false
    }
  }
  true
}

///|
fn as_port(raw : Json) -> Int32? {
  match raw {
    Number(n, ..) if n >= 1.0 && n <= 65535.0 && n.to_int().to_double() == n =>
      Some(n.to_int())
    _ => None
  }
}

///|
priv enum Resolution {
  Found(Int32)
  Missing
  WrongProtocol
  Invalid
}

///|
fn resolve_name(
  backend : Resource,
  name : String,
  protocol : String,
) -> Resolution {
  let pod = if backend.kind == "Pod" {
    backend.spec
  } else {
    get(get(backend.spec, "template"), "spec")
  }
  let mut result = Missing
  for group in ["containers", "initContainers"] {
    for c in items(pod, group) {
      // Only native sidecars, not one-shot init containers, stay available.
      if group == "initContainers" && str(c, "restartPolicy") != "Always" {
        continue
      }
      for p in items(c, "ports") {
        if str(p, "name") == name {
          if str(p, "protocol", fallback="TCP") == protocol {
            return match as_port(get(p, "containerPort")) {
              Some(num) => Found(num)
              None => Invalid
            }
          }
          result = WrongProtocol
        }
      }
    }
  }
  result
}

///|
fn check_service(
  bundle : Bundle,
  service : Resource,
  findings : Array[Finding],
  targets : Array[Target],
  notes : Array[Finding],
) -> Unit {
  // Endpoints for selectorless Services can be created outside this bundle.
  if str(service.spec, "type") == "ExternalName" {
    service.report(
      notes, "EXT001", "/spec/type", "ExternalName resolution depends on DNS",
    )
    return
  }
  guard get(service.spec, "selector") is Object(selector) &&
    !selector.is_empty() else {
    guard bundle.slices.get(service.ns_name + "/" + service.name)
      is Some(slices) else {
      service.report(
        notes, "EXT002", "/spec", "No Pod selector. Check the externally managed EndpointSlices",
      )
      return
    }
    check_slices(service, slices, findings, targets, notes)
    return
  }
  let candidates = bundle.workloads.get_or_default(service.ns_name, [])
  let matches = candidates.filter(backend => labels_match(selector, backend))
  if matches.is_empty() {
    service.report(
      findings, "SVC001", "/spec/selector", "No Pod template in this namespace matches every selector. Check template labels or include the missing workload",
    )
    return
  }
  for backend in matches {
    let id = backend.id()
    if backend.kind == "CronJob" || backend.kind == "Job" {
      service.report(
        notes,
        "LIFE001",
        "/spec/selector",
        "This selector includes \{id}. Batch Pods can disappear between runs",
      )
    } else if get(backend.spec, "replicas") is Number(0.0, ..) {
      service.report(
        notes,
        "LIFE002",
        "/spec/selector",
        "\{id} declares zero replicas. This template may provide no live endpoint",
      )
    }
  }
  for i, port in items(service.spec, "ports") {
    let path = "/spec/ports/\{i}"
    guard as_port(get(port, "port")) is Some(exposed) else {
      service.report(
        findings,
        "SVC004",
        path + "/port",
        "Expected a port number from 1 through 65535",
      )
      continue
    }
    let protocol = str(port, "protocol", fallback="TCP")
    let target = get(port, "targetPort")
    for backend in matches {
      let resolution = match target {
        Null => Found(exposed)
        String(name) if name != "" => resolve_name(backend, name, protocol)
        _ =>
          match as_port(target) {
            Some(n) => Found(n)
            None => Invalid
          }
      }
      let id = backend.id()
      let name = str(port, "targetPort")
      match resolution {
        Found(n) =>
          targets.push({
            service: service.id(),
            port: exposed,
            protocol,
            workload: id,
            target: n,
          })
        Missing =>
          service.report(
            findings,
            "SVC002",
            path + "/targetPort",
            "\{id} has no container port named \{name}. Align the name in this template with the Service",
          )
        WrongProtocol =>
          service.report(
            findings,
            "SVC003",
            path,
            "\{id} declares \{name} with a different protocol. Expected \{protocol}",
          )
        Invalid =>
          service.report(
            findings,
            "SVC004",
            path + "/targetPort",
            "Invalid port mapping for \{id}. Check targetPort and containerPort",
          )
      }
    }
  }
}
