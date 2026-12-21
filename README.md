# Kube Route Lint

**部署前检查 Kubernetes JSON 中的路由关系。** 从 Ingress 引用到 Service 暴露的端口，再到每个被选中的 Pod 模板，在本地找出跨清单的配置错误。核心库与命令行用 MoonBit 实现，无须集群、凭据、第三方依赖或联网服务。

An offline MoonBit library and CLI for checking Kubernetes routing references. Feed it a rendered JSON bundle and get the working Service mappings alongside every finding.

## 一分钟重现一次蓝绿发布故障

一条 Service 的 web 端口同时服务两个版本。蓝版容器用 8080，绿版用 8081，两个端口都叫 http，因此可以共用同一个命名 targetPort。某次变更中，Ingress 错把 8080 当作 Service 的端口，绿版还把 http 改成了 admin。这两处单独看都可能通过资源格式检查。

准备 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和 Node.js 22.3 或以上版本。仓库已设置 JS 构建目标。进入项目根目录执行以下命令。

```sh
moon run cmd/main -- examples/working.json
moon run cmd/main -- examples/broken.json
```

[正常清单](examples/working.json) 的结果包含两条端口映射。

```text
Service/checkout/cart 80/TCP -> Deployment/checkout/cart-blue 8080
Service/checkout/cart 80/TCP -> Deployment/checkout/cart-green 8081
4 checked, 0 ignored, 2 mappings, 0 findings
```

[异常清单](examples/broken.json) 应以非零状态退出，保留蓝版的映射，同时报告两处问题。

| 代码 | 错误位置 | 在示例中怎样修复 |
| --- | --- | --- |
| ING002 | `/items/0/spec/rules/0/http/paths/0/backend/service/port` | 将 `{"number":8080}` 改为 `{"name":"web"}` 或 `{"number":80}` |
| SVC002 | `/items/1/spec/ports/0/targetPort` | 此处声明名为 http 的目标端口。根据诊断中的 cart-green 定位到它的容器端口，将 admin 改回 http，蓝版保持原样 |

[端到端测试](tests/cli.test.mjs) 在内存中只修正上述两个字段，再次执行程序，验证两个目标端口恢复为 8080 和 8081。

## 放入 CI

```sh
moon build --target js --release
node _build/js/release/build/cmd/main/main.js --json examples/working.json
```

命令支持 `[--json|--sarif] <file.json|->`，使用 `-` 从标准输入读取。多个文件可以一起检查，例如 `moon run cmd/main -- ingress.json service.json pods.json`。文件顺序不影响引用解析，每条诊断保留 source 文件名和文件内路径，跨文件的重复资源视为输入错误。输入可以是单个资源、对象数组、Kubernetes List 或 PodList、ServiceList 等已支持资源的类型化列表。请先把多文档 YAML 转成一份 JSON，保留目标命名空间下完整的 Service 和工作负载。空命名空间按 default 处理。

可切换到 SARIF 2.1.0 格式，例如 `moon run cmd/main -- --sarif examples/working.json`。每项结果按错误或提示标注，保留来源文件、资源名和 JSON Pointer。使用逻辑位置，不推测源码行号，要求物理行号的代码扫描平台可能无法显示行内批注。

编译产物直接由 Node 运行时，退出码 **0** 表示未发现所检查的问题，**1** 表示发现路由问题，**2** 表示输入有误或无法读取。退出码 0 和 1 时，`--json` 向标准输出写一份报告。退出码 2 时，请从标准错误读取原因。

| 字段 | 含义 |
| --- | --- |
| checked / ignored | 已识别与忽略的资源数，列表容器不计数 |
| targets | 每个 Service 端口能映射到的工作负载、协议和目标端口。映射成功不代表进程确实在监听 |
| notes | 非阻断提醒。外部管理、零副本和临时批处理后端需要结合运行状态核实 |
| findings | 每项包含 source、code、resource、path 和 message。path 是指向原始文档字段的 JSON Pointer |

## 规则及边界

| 代码 | 检查内容 |
| --- | --- |
| ING001 | 默认后端和每条 HTTP 路径引用的 Service 必须位于同一命名空间并包含在输入中 |
| ING002 | Ingress 引用必须匹配 Service 暴露的端口名或端口号 |
| ING003 | HTTP 路径需要可用的 TCP 服务端口 |
| ING004 | 同一 Ingress 类别的相同域名、路径和路径类型指向不同后端，仅提示，避免把灰度分流误判为错误 |
| EPS001 / EPS002 | 关联切片中找不到同名同协议的端口，或找不到明确就绪的地址。前者阻断，后者仅提示 |
| EXT001 / EXT002 | 外部 DNS 或手动维护的 EndpointSlice 需要额外验证，仅提示 |
| LIFE001 / LIFE002 | 选择器选中了 Job、CronJob 的短时实例或副本数为零的工作负载，仅提示 |
| WRK001 | 工作负载自身的 selector 与 Pod 模板不匹配。拒绝将该模板当成可用后端 |
| SVC001 | Service 的全部选择标签必须同时匹配至少一个同命名空间 Pod 或工作负载模板 |
| SVC002 | 每个匹配后端都需提供指定名称的容器端口，以防只有少数实例能提供服务 |
| SVC003 | 端口名一致还要求协议一致，省略协议时默认 TCP |
| SVC004 | 解析目标端口时检测非法范围、非整数或无效的映射值 |

- 以 networking.k8s.io/v1 的 Ingress 结构为准。支持 Service、Pod、Deployment、StatefulSet、DaemonSet、ReplicaSet、ReplicationController、Job 和 CronJob。按 kind 识别对象，不检验 API 版本或完整 schema。建议与 Kubernetes 的字段校验一起使用。
- 对 Service 选择器按 workload 的 Pod 模板标签匹配。普通容器和 restartPolicy 为 Always 的初始化容器都可提供命名端口。明确的数字端口不要求声明 containerPort。省略 targetPort 时沿用 Service 端口。
- 自定义资源后端不参与 Ingress 检查。冲突提示仅比较完全相同的路由键，支持按端口名和数字归一，跨命名空间比较同类别入口。不模拟通配域名、路径前缀覆盖关系或特定控制器策略。无选择器、空选择器及 ExternalName Service 不推断 Pod。对前两种 Service，若提供了同命名空间且有 kubernetes.io/service-name 标签的 EndpointSlice，则汇总切片端口检查。按切片计映射，不打印地址。未提供切片时只提示。对于无头 Service，不模拟 DNS 或控制器的特殊行为。
- 输入必须包含足够的上下文。清单不完整会报告缺失引用。无法检查实际就绪状态、DNS、网络策略、证书和集群控制器行为。目标数按模板而非副本计数。
- 重复 JSON 键、缺少必要元数据、重复资源标识或仅包含不支持的资源会导致输入失败。请只处理可信的、经过渲染的清单。程序一次性读取整个输入。

## 在 MoonBit 中复用

导入 `"dmulizhihui/kube_route_lint" @lint` 后调用 `@lint.analyze(input)`，返回 Report 或抛出 InputError。处理多份文档时可调用 `@lint.analyze_files([("a.json", first), ("b.json", second)])`。公开类型见 [pkg.generated.mbti](pkg.generated.mbti)。核心逻辑不执行 I/O，仅命令行入口使用 Node 读取参数、文件和设置退出码。

## 验证

```sh
moon check
moon test
moon build --target js --release
node --test tests/cli.test.mjs
```

测试环境为 Windows x64，moon 0.1.20261207、moonc v1.0.0-rc2 和 Node.js 24.13.0。MoonBit 用例覆盖命名空间隔离、类型化列表、默认后端、协议、标签、滚动升级和非法输入等场景。另有独立命令行测试覆盖编译产物、标准输入、机器报告、退出码和修复后的重新验证。

## 来源、许可与开发说明

本项目为原创实现，按 [Apache-2.0](LICENSE) 许可发布。示例使用合成数据，未引入或移植 Kubernetes 源码。行为参考 [Ingress API](https://kubernetes.io/docs/reference/kubernetes-api/networking/ingress-v1/)、[Service API](https://kubernetes.io/docs/reference/kubernetes-api/core/service-v1/) 和 [EndpointSlice 端口解析语义](https://github.com/kubernetes/kubernetes/blob/master/staging/src/k8s.io/endpointslice/utils.go)。使用 Codex 辅助需求拆解、代码实现、用例设计、测试执行及文档撰写。
