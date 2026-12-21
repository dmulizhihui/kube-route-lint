///|
/// A Service can match a template that the controller itself cannot create.
fn expression_matches(expr : Json, labels : Map[String, Json]) -> Bool {
  let key = str(expr, "key")
  let label = labels.get(key)
  let values = items(expr, "values")
  if key == "" {
    return false
  }
  match str(expr, "operator") {
    "Exists" => values.is_empty() && label is Some(_)
    "DoesNotExist" => values.is_empty() && label is None
    "In" | "NotIn" => {
      if values.is_empty() {
        return false
      }
      let present = match label {
        Some(v) => values.contains(v)
        None => false
      }
      // NotIn also matches a missing key.
      if str(expr, "operator") == "NotIn" {
        !present
      } else {
        present
      }
    }
    _ => false
  }
}

///|
fn valid_controller(w : Resource, findings : Array[Finding]) -> Bool {
  match w.kind {
    "Deployment" | "ReplicaSet" | "StatefulSet" | "DaemonSet" => ()
    _ => return true
  }
  let selector = get(w.spec, "selector")
  // Check explicit constraints only. API field presence is a schema concern.
  if selector == @json.null {
    return true
  }
  let meta = get(get(w.spec, "template"), "metadata")
  let labels = match get(meta, "labels") {
    Object(m) => m
    _ => {}
  }
  let mut valid = true
  if get(selector, "matchLabels") is Object(criteria) {
    for k, v in criteria {
      if labels.get(k) != Some(v) {
        w.report(
          findings,
          "WRK001",
          "/spec/selector/matchLabels",
          "The Pod template does not satisfy the controller label \{k}",
        )
        valid = false
      }
    }
  }
  for i, expr in items(selector, "matchExpressions") {
    if !expression_matches(expr, labels) {
      w.report(
        findings,
        "WRK001",
        "/spec/selector/matchExpressions/\{i}",
        "The selector expression is invalid or excludes its own Pod template",
      )
      valid = false
    }
  }
  valid
}

///|
fn check_controllers(bundle : Bundle, findings : Array[Finding]) -> Unit {
  for _, workloads in bundle.workloads {
    workloads.retain(w => valid_controller(w, findings))
  }
}
