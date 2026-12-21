///|
/// Selectorless Services rely on manually managed slices. A single slice
/// need not expose every port, so aggregate the matches by Service port.
fn check_slices(
  service : Resource,
  slices : Array[Resource],
  findings : Array[Finding],
  targets : Array[Target],
  notes : Array[Finding],
) -> Unit {
  for i, port in items(service.spec, "ports") {
    let path = "/spec/ports/\{i}"
    guard as_port(get(port, "port")) is Some(exposed) else {
      service.report(findings, "SVC004", path, "Invalid exposed Service port")
      continue
    }
    let protocol = str(port, "protocol", fallback="TCP")
    let name = str(port, "name")
    let mut mapped = false
    let mut ready = false
    for slice in slices {
      for p in items(slice.spec, "ports") {
        if str(p, "name") != name ||
          str(p, "protocol", fallback="TCP") != protocol {
          continue
        }
        guard as_port(get(p, "port")) is Some(target) else { continue }
        mapped = true
        targets.push({
          service: service.id(),
          port: exposed,
          protocol,
          workload: slice.id(),
          target,
        })
        for endpoint in items(slice.spec, "endpoints") {
          let state = get(get(endpoint, "conditions"), "ready")
          if !items(endpoint, "addresses").is_empty() && state is True {
            ready = true
          }
        }
      }
    }
    if !mapped {
      service.report(
        findings,
        "EPS001",
        path,
        "No linked EndpointSlice declares a numeric target with the matching name and \{protocol} protocol. Include all slices or check the port definitions",
      )
    } else if !ready {
      service.report(
        notes, "EPS002", path, "No linked endpoint for this port has both addresses and an explicit ready condition. Verify readiness separately",
      )
    }
  }
}
