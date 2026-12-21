///|
test "a CronJob can temporarily match a production Service" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"app"},"spec":{
      #|  "selector":{"app":"a"},"ports":[{"port":80,"targetPort":"http"}]}},
      #| {"kind":"CronJob","metadata":{"name":"export"},"spec":{"jobTemplate":{"spec":{"template":{
      #|  "metadata":{"labels":{"app":"a"}},"spec":{"containers":[{"ports":[{"name":"http","containerPort":8080}]}]}}}}}}]
    ),
  )
  assert_eq(r.targets[0].target, 8080)
  assert_eq(r.notes[0].code, "LIFE001")
  assert_eq(r.findings.length(), 0)
}

///|
test "zero replicas do not imply the port mapping itself is broken" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"app"},"spec":{
      #|  "selector":{"app":"a"},"ports":[{"port":80}]}},
      #| {"kind":"Deployment","metadata":{"name":"app"},"spec":{
      #|  "replicas":0,"template":{"metadata":{"labels":{"app":"a"}}}}}]
    ),
  )
  assert_eq(r.notes[0].code, "LIFE002")
  assert_eq(r.findings.length(), 0)
}

///|
test "distinguish external DNS from external endpoint management" {
  let r = @kube_route_lint.analyze(
    (
      #|{"kind":"ServiceList","items":[
      #| {"metadata":{"name":"db"},"spec":{"type":"ExternalName","externalName":"db.example.org"}},
      #| {"metadata":{"name":"db2"},"spec":{"ports":[{"port":5432}]}}]}
    ),
  )
  assert_eq(r.notes[0].code, "EXT001")
  assert_eq(r.notes[1].code, "EXT002")
  assert_eq(r.findings.length(), 0)
}
