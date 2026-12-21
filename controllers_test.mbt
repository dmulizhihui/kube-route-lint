///|
test "reject a template that looks valid to the Service but not its Deployment" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Deployment","metadata":{"name":"orders"},"spec":{
      #| "selector":{"matchLabels":{"app":"orders","version":"v1"}},
      #| "template":{"metadata":{"labels":{"app":"orders","version":"v2"}}}}},
      #| {"kind":"Service","metadata":{"name":"orders"},"spec":{
      #| "selector":{"app":"orders"},"ports":[{"port":80}]}}]
    ),
  )
  assert_eq(r.findings.length(), 2)
  assert_eq(r.findings[0].code, "WRK001")
  assert_eq(r.findings[1].code, "SVC001")
  assert_eq(r.targets.length(), 0)
}

///|
test "an absent key passes NotIn and DoesNotExist while an empty value counts as present" {
  let r = @kube_route_lint.analyze(
    (
      #|{"kind":"DaemonSet","metadata":{"name":"agent"},"spec":{
      #| "selector":{"matchExpressions":[
      #|  {"key":"stage","operator":"NotIn","values":["dev"]},
      #|  {"key":"ignore","operator":"DoesNotExist"},
      #|  {"key":"role","operator":"In","values":["api","ui"]},
      #|  {"key":"enabled","operator":"Exists"}]},
      #| "template":{"metadata":{"labels":{"role":"api","enabled":""}}}}}
    ),
  )
  assert_eq(r.findings.length(), 0)
}

///|
test "a single unsatisfied expression is enough to exclude a matching template" {
  let r = @kube_route_lint.analyze(
    (
      #|{"kind":"StatefulSet","metadata":{"name":"db"},"spec":{
      #| "selector":{"matchLabels":{"role":"db"},"matchExpressions":[
      #|  {"key":"role","operator":"Exists"},{"key":"tier","operator":"In","values":["cache"]}]},
      #| "template":{"metadata":{"labels":{"role":"db"}}}}}
    ),
  )
  assert_eq(r.findings.length(), 1)
  assert_eq(r.findings[0].path, "/spec/selector/matchExpressions/1")
}
