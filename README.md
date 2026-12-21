# Kube Route Lint

Follow Kubernetes routes from Ingress to Service to each selected Pod template **before deployment**. A small, offline MoonBit library and CLI for reviewing rendered JSON manifests.

The [working release](examples/working.json) routes to blue and green Pods on different numeric ports through one shared name. In the [broken release](examples/broken.json) an Ingress points at a container port instead of the Service port, and a port rename leaves only one backend usable. A schema check alone cannot establish these links.

## Scope

- Match Service references within the Ingress namespace and resolve named or numeric Service ports.
- Compare selectors against Pod **template** labels.
- Follow named target ports through the containers of each matching workload and check protocols.
- Report the resource, its field and the repair needed, without contacting a cluster.

Built in MoonBit with AI assistance for design, implementation, tests and documentation. Original implementation under Apache-2.0. The examples use synthetic workloads and contain no cluster data.
