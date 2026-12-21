///|
test "manually managed endpoint ports can be spread across multiple slices" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"db"},"spec":{"ports":[{"name":"read","port":5001},{"name":"write","port":5002}]}},
      #| {"kind":"EndpointSliceList","items":[
      #|  {"metadata":{"name":"a","labels":{"kubernetes.io/service-name":"db"}},
      #|   "ports":[{"name":"read","port":5432}],"endpoints":[{"addresses":["10.0.0.1"],"conditions":{"ready":true}}]},
      #|  {"metadata":{"name":"b","labels":{"kubernetes.io/service-name":"db"}},
      #|   "ports":[{"name":"write","port":5433}],"endpoints":[{"addresses":["10.0.0.2"],"conditions":{"ready":false}}]}]}]
    ),
  )
  assert_eq(r.targets.length(), 2)
  assert_eq(r.targets[1].target, 5433)
  assert_eq(r.notes[0].code, "EPS002")
  assert_eq(r.notes[0].path, "/0/spec/ports/1")
  assert_eq(r.findings.length(), 0)
}

///|
test "neither a different namespace nor a wrong protocol supplies the missing target" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"db"},"spec":{"ports":[{"name":"data","port":5001}]}},
      #| {"kind":"EndpointSlice","metadata":{"name":"a","namespace":"other","labels":{"kubernetes.io/service-name":"db"}},
      #|   "ports":[{"name":"data","port":5432}]},
      #| {"kind":"EndpointSlice","metadata":{"name":"b","labels":{"kubernetes.io/service-name":"db"}},
      #|   "ports":[{"name":"data","port":5432,"protocol":"UDP"}]}]
    ),
  )
  assert_eq(r.targets.length(), 0)
  assert_eq(r.findings[0].code, "EPS001")
}
