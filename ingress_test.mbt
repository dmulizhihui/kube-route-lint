///|
test "resolve a named default port and a numbered rule, even if Service appears later" {
  let r = @kube_route_lint.analyze(
    (
      #|{"kind":"List","items":[
      #| {"kind":"Ingress","metadata":{"name":"a"},"spec":{
      #|   "defaultBackend":{"service":{"name":"b","port":{"name":"api"}}},
      #|   "rules":[{"http":{"paths":[{"backend":{"service":{"name":"b","port":{"number":80}}}}]}}]}},
      #| {"kind":"Service","metadata":{"name":"b","namespace":"default"},"spec":{
      #|   "ports":[{"port":80,"name":"api","targetPort":9000}]}},
      #| {"kind":"Secret","metadata":{"name":"c"}}]}
    ),
  )
  assert_eq(r.checked, 2)
  assert_eq(r.ignored, 1)
  assert_eq(r.findings.length(), 0)
}

///|
test "same name in another namespace does not satisfy a reference" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Ingress","metadata":{"name":"edge","namespace":"shop"},"spec":{
      #|  "defaultBackend":{"service":{"name":"web","port":{"name":"api"}}}}},
      #| {"kind":"ServiceList","items":[{"metadata":{"name":"web"},"spec":{"ports":[{"port":80,"name":"api"}]}}]}]
    ),
  )
  assert_eq(r.findings[0].code, "ING001")
  assert_eq(r.findings[0].path, "/0/spec/defaultBackend/service/name")
  assert_eq(r.findings[0].resource, "Ingress/shop/edge")
}

///|
test "report both a target port used instead of the Service port and a UDP backend" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Ingress","metadata":{"name":"edge"},"spec":{
      #|  "rules":[{"http":{"paths":[
      #|   {"backend":{"service":{"name":"web","port":{"number":8080}}}},
      #|   {"backend":{"service":{"name":"web","port":{"name":"dns"}}}},
      #|   {"backend":{"resource":{"kind":"Bucket","name":"images"}}}]}}]}},
      #| {"kind":"Service","metadata":{"name":"web"},"spec":{"ports":[
      #|   {"port":80,"name":"api","targetPort":8080},{"port":53,"name":"dns","protocol":"UDP"}]}}]
    ),
  )
  assert_eq(r.findings.length(), 2)
  assert_eq(r.findings[0].code, "ING002")
  assert_eq(
    r.findings[0].path,
    "/0/spec/rules/0/http/paths/0/backend/service/port",
  )
  assert_eq(r.findings[1].code, "ING003")
}

///|
test "mixed UDP and TCP at the same number can serve HTTP" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Ingress","metadata":{"name":"edge"},"spec":{
      #|  "defaultBackend":{"service":{"name":"web","port":{"number":80}}}}},
      #| {"kind":"Service","metadata":{"name":"web"},"spec":{"ports":[
      #|   {"port":80,"name":"udp","protocol":"UDP"},{"port":80,"name":"http"}]}}]
    ),
  )
  assert_eq(r.findings.length(), 0)
}

///|
test "fail closed on ambiguous or unusable inputs" {
  for
    input in [
      "",
      "[]",
      "{\"kind\":\"Service\",\"kind\":\"Pod\"}",
      "{\"kind\":\"List\",\"items\":1}",
      "{\"kind\":\"ConfigMap\"}",
      "{\"kind\":\"Service\",\"metadata\":{}}",
      "{\"kind\":\"Service\",\"metadata\":{\"name\":\"s\"}}",
      (
        #|{"kind":"ServiceList","items":[{"metadata":{"name":"s"},"spec":{}},{"metadata":{"name":"s"},"spec":{}}]}
      ),
    ] {
    let rejected = try {
      ignore(@kube_route_lint.analyze(input))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}
