///|
test "conflicting backends across namespaces are advisory, not controller policy" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"app","namespace":"foo"},"spec":{"ports":[{"port":80}]}},
      #| {"kind":"Service","metadata":{"name":"app","namespace":"bar"},"spec":{"ports":[{"port":80}]}},
      #| {"kind":"Ingress","metadata":{"name":"edge","namespace":"foo","annotations":{"kubernetes.io/ingress.class":"public"}},
      #|  "spec":{"rules":[{"host":"shop.io","http":{"paths":[
      #|   {"path":"/","pathType":"Prefix","backend":{"service":{"name":"app","port":{"number":80}}}}]}}]}},
      #| {"kind":"Ingress","metadata":{"name":"edge","namespace":"bar"},"spec":{"ingressClassName":"public",
      #|  "rules":[{"host":"shop.io","http":{"paths":[
      #|   {"path":"/","pathType":"Prefix","backend":{"service":{"name":"app","port":{"number":80}}}}]}}]}}]
    ),
  )
  assert_eq(r.findings.length(), 0)
  assert_eq(r.notes[0].code, "ING004")
  assert_eq(r.notes[0].path, "/3/spec/rules/0/http/paths/0")
}

///|
test "a port alias and paths on different classes do not collide" {
  let r = @kube_route_lint.analyze(
    (
      #|[{"kind":"Service","metadata":{"name":"a"},"spec":{"ports":[{"name":"http","port":80},{"name":"other","port":81}]}},
      #| {"kind":"Ingress","metadata":{"name":"one"},"spec":{"ingressClassName":"public",
      #|  "rules":[{"host":"shop.io","http":{"paths":[
      #|   {"path":"/","pathType":"Prefix","backend":{"service":{"name":"a","port":{"number":80}}}},
      #|   {"path":"/","pathType":"Prefix","backend":{"service":{"name":"a","port":{"name":"http"}}}}]}}]}},
      #| {"kind":"Ingress","metadata":{"name":"two"},"spec":{"ingressClassName":"private",
      #|  "rules":[{"host":"shop.io","http":{"paths":[
      #|   {"path":"/","pathType":"Prefix","backend":{"service":{"name":"a","port":{"number":81}}}}]}}]}}]
    ),
  )
  assert_eq(r.findings.length(), 0)
  assert_true(!r.notes.any(n => n.code == "ING004"))
}
