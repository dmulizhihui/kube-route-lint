///|
/// An invalid bundle is distinct from valid resources with broken references.
#derive(Debug)
pub suberror InputError {
  InputError(String)
}

///|
/// The path is a JSON Pointer into the input document.
#derive(ToJson)
pub struct Finding {
  source : String
  code : String
  resource : String
  path : String
  message : String
}

///|
priv struct Resource {
  source : String
  ns_name : String
  kind : String
  name : String
  root : String
  metadata : Json
  spec : Json
}

///|
fn Resource::id(self : Resource) -> String {
  "\{self.kind}/\{self.ns_name}/\{self.name}"
}

///|
fn Resource::report(
  self : Resource,
  findings : Array[Finding],
  code : String,
  path : String,
  message : String,
) -> Unit {
  findings.push({
    source: self.source,
    code,
    resource: self.id(),
    path: self.root + path,
    message,
  })
}

///|
fn get(obj : Json, key : String) -> Json {
  match obj {
    Object(m) => m.get_or_default(key, @json.null)
    _ => @json.null
  }
}

///|
fn str(obj : Json, key : String, fallback~ : String = "") -> String {
  match get(obj, key) {
    String(s) => s
    _ => fallback
  }
}

///|
fn items(obj : Json, key : String) -> Array[Json] {
  match get(obj, key) {
    Array(a) => a
    _ => []
  }
}

///|
priv struct Bundle {
  seen : Map[String, Bool]
  slices : Map[String, Array[Resource]]
  services : Map[String, Resource]
  ingresses : Array[Resource]
  workloads : Map[String, Array[Resource]]
  mut ignored : Int32
}

///|
fn supported(kind : String) -> Bool {
  match kind {
    "Ingress"
    | "EndpointSlice"
    | "Service"
    | "Pod"
    | "Deployment"
    | "DaemonSet"
    | "StatefulSet"
    | "ReplicaSet"
    | "CronJob"
    | "Job"
    | "ReplicationController" => true
    _ => false
  }
}

///|
fn Bundle::add(
  self : Bundle,
  raw : Json,
  source : String,
  root : String,
  inherited~ : String = "",
) -> Unit raise InputError {
  let kind = str(raw, "kind", fallback=inherited)
  guard kind != "" else { raise InputError("\{root}/kind is required") }
  if kind == "List" ||
    (kind.has_suffix("List") && supported(kind[:kind.length() - 4].to_owned())) {
    let child_kind = kind[:kind.length() - 4].to_owned()
    guard get(raw, "items") is Array(entries) else {
      raise InputError("\{root}/items must be an array")
    }
    for i, child in entries {
      self.add(child, source, "\{root}/items/\{i}", inherited=child_kind)
    }
    return
  }
  if !supported(kind) {
    self.ignored += 1
    return
  }
  let metadata = get(raw, "metadata")
  let name = str(metadata, "name")
  guard name != "" else {
    raise InputError("\{root}/metadata/name is required")
  }
  let ns = str(metadata, "namespace")
  let ns_name = if ns == "" { "default" } else { ns }
  let spec = if kind == "EndpointSlice" { raw } else { get(raw, "spec") }
  guard spec is Object(_) else {
    raise InputError("\{root}/spec must be an object")
  }
  let spec = if kind == "CronJob" {
    get(get(spec, "jobTemplate"), "spec")
  } else {
    spec
  }
  let resource : Resource = {
    source,
    kind,
    name,
    ns_name,
    root,
    spec,
    metadata,
  }
  guard !self.seen.contains(resource.id()) else {
    raise InputError("\{root} duplicates \{resource.id()}")
  }
  self.seen[resource.id()] = true
  match kind {
    "Service" => self.services["\{ns_name}/\{name}"] = resource
    "Ingress" => self.ingresses.push(resource)
    "EndpointSlice" => {
      let service = str(get(metadata, "labels"), "kubernetes.io/service-name")
      self.slices.get_or_init("\{ns_name}/\{service}", () => []).push(resource)
    }
    _ => self.workloads.get_or_init(ns_name, () => []).push(resource)
  }
}

///|
fn parse_bundle(inputs : Array[(String, String)]) -> Bundle raise InputError {
  let bundle : Bundle = {
    seen: {},
    slices: {},
    services: {},
    ingresses: [],
    workloads: {},
    ignored: 0,
  }
  let files : Map[String, Bool] = Map([])
  for pair in inputs {
    let (source, input) = pair
    if files.contains(source) {
      raise InputError("Duplicate input name \{source}")
    }
    files[source] = true
    let raw = @json.parse(input, reject_duplicate_keys=true) catch {
      _ =>
        raise InputError(
          "\{source} expected JSON without duplicate keys, up to 128 levels deep",
        )
    }
    try {
      match raw {
        Array(entries) =>
          for i, entry in entries {
            bundle.add(entry, source, "/\{i}")
          }
        _ => bundle.add(raw, source, "")
      }
    } catch {
      InputError(message) => raise InputError("\{source} \{message}")
    }
  }
  if bundle.seen.is_empty() {
    raise InputError("No supported Kubernetes resources found")
  }
  bundle
}
