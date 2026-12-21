///|
test "a rolling update can bind the same name to two different port numbers" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"web"},"spec":{
      #|   "selector":{"app":"web"},"ports":[{"port":80,"targetPort":"api"}]}},
      #| {"kind":"Deployment","metadata":{"name":"blue"},"spec":{"template":{
      #|   "metadata":{"labels":{"app":"web","color":"blue"}},
      #|   "spec":{"containers":[{"ports":[{"name":"api","containerPort":9000}]}]}}}},
      #| {"kind":"Deployment","metadata":{"name":"green"},"spec":{"template":{
      #|   "metadata":{"labels":{"app":"web","color":"green"}},
      #|   "spec":{"containers":[{},{"ports":[{"name":"api","containerPort":9090}]}]}}}}]
    ),
  )
  assert_eq(r.findings.length(), 0)
  assert_eq(r.targets.length(), 2)
  assert_eq(r.targets[0].target, 9000)
  assert_eq(r.targets[1].target, 9090)
  assert_eq(r.targets[1].protocol, "TCP")
}

///|
test "match all keys against Pod labels, not Deployment metadata or another namespace" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"db"},"spec":{
      #|   "selector":{"app":"db","role":"read"},"ports":[{"port":5432}]}},
      #| {"kind":"Deployment","metadata":{"name":"db","labels":{"app":"db","role":"read"}},
      #|  "spec":{"template":{"metadata":{"labels":{"app":"db","role":"write"}}}}},
      #| {"kind":"Pod","metadata":{"name":"db","namespace":"other","labels":{"app":"db","role":"read"}},"spec":{}}]
    ),
  )
  assert_eq(r.findings[0].code, "SVC001")
  assert_eq(r.findings[0].path, "/0/spec/selector")
  assert_eq(r.targets.length(), 0)
}

///|
test "report every broken backend and retain the working one" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"s"},"spec":{
      #|  "selector":{"app":"dns"},"ports":[{"port":53,"targetPort":"resolver","protocol":"UDP"}]}},
      #| {"kind":"PodList","items":[
      #|   {"metadata":{"name":"a","labels":{"app":"dns"}},"spec":{"containers":[{}]}},
      #|   {"metadata":{"name":"b","labels":{"app":"dns"}},"spec":{"containers":[{"ports":[{"name":"resolver","containerPort":8053}]}]}},
      #|   {"metadata":{"name":"c","labels":{"app":"dns"}},"spec":{"containers":[{"ports":[{"name":"resolver","containerPort":8053,"protocol":"UDP"}]}]}}]}]
    ),
  )
  assert_eq(r.findings.length(), 2)
  assert_eq(r.findings[0].code, "SVC002")
  assert_eq(r.findings[0].path, "/0/spec/ports/0/targetPort")
  assert_eq(r.findings[1].code, "SVC003")
  assert_eq(r.targets.length(), 1)
  assert_eq(r.targets[0].workload, "Pod/default/c")
}

///|
test "only restartable init containers can serve a named target" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"s"},"spec":{
      #|  "selector":{"app":"x"},"ports":[{"port":80,"targetPort":"proxy"}]}},
      #| {"kind":"Pod","metadata":{"name":"job","labels":{"app":"x"}},"spec":{
      #|  "initContainers":[{"ports":[{"name":"proxy","containerPort":8079}]}]}},
      #| {"kind":"Pod","metadata":{"name":"sidecar","labels":{"app":"x"}},"spec":{
      #|  "initContainers":[{"restartPolicy":"Always","ports":[{"name":"proxy","containerPort":8080}]}]}}]
    ),
  )
  assert_eq(r.findings.length(), 1)
  assert_eq(r.findings[0].code, "SVC002")
  assert_eq(r.targets[0].workload, "Pod/default/sidecar")
}

///|
test "omitted and numeric targets do not require containerPort declarations" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"s"},"spec":{
      #|  "selector":{"app":"x"},"ports":[{"port":80},{"port":443,"targetPort":8443}]}},
      #| {"kind":"Pod","metadata":{"name":"serve","labels":{"app":"x"}},"spec":{"containers":[{}]}}]
    ),
  )
  assert_eq(r.findings.length(), 0)
  assert_eq(r.targets[0].target, 80)
  assert_eq(r.targets[1].target, 8443)
}

///|
test "do not invent a backend for selectorless and ExternalName Services" {
  let r = @kube_route_lint.analyze(
    (
      #|{"kind":"ServiceList","items":[
      #| {"metadata":{"name":"one"},"spec":{}},
      #| {"metadata":{"name":"two"},"spec":{"selector":{}}},
      #| {"metadata":{"name":"three"},"spec":{"type":"ExternalName","selector":{"dummy":"x"}}}]}
    ),
  )
  assert_eq(r.checked, 3)
  assert_eq(r.targets.length(), 0)
  assert_eq(r.findings.length(), 0)
}

///|
test "invalid numbers are not rounded into valid ports" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"s"},"spec":{
      #|  "selector":{"app":"x"},"ports":[{"port":0},{"port":443,"targetPort":8443.5},{"port":65536}]}},
      #| {"kind":"Pod","metadata":{"name":"serve","labels":{"app":"x"}},"spec":{"containers":[{}]}}]
    ),
  )
  assert_eq(r.findings.length(), 3)
  assert_eq(r.findings[1].code, "SVC004")
  assert_eq(r.targets.length(), 0)
}
