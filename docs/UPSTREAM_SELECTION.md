# 上游选型记录：为什么是 PaintFE

- 调研日期：2026-12-27
- 需求原文要点：人气高、有应用价值、**实用的图片编辑器**（不要 Photoshop 那么强大）、语言不限、UI 友好、易于集成、要在 Linux 上集成进自己的 APP，再接入 Pascal 并开源。
- 数据来源：GitHub 仓库元数据（`stargazers_count`、`license`、主语言、最近提交/归档状态），数值为调研时点。

## 1. 候选矩阵

| 项目 | 星数 | 语言 | 许可 | 形态 | 结论 |
| --- | --- | --- | --- | --- | --- |
| storytold/photocraft | 86k | Rust | Apache-2.0 | 桌面编辑器（自称从零重写 Photoshop） | 排除：功能与体量过重，与“不要像 Photoshop”冲突 |
| Graphite | 28k | Rust | Apache-2.0 | 综合 2D 创作套件 | 排除：节点式创作套件，过重 |
| storytold/lightcraft | 17k | Rust | 开源 | RAW 显影 | 排除：只做 RAW 显影，不是通用编辑器 |
| T8RIN/ImageToolbox | 16k | Kotlin | 开源 | Android 应用 | 排除：移动端，无法作为 Linux 服务集成 |
| RapidRAW | 11.7k | TypeScript | AGPL-3.0 | RAW 显影（桌面） | 排除：RAW 导向 + AGPL 传染性 |
| vue-fabric-editor | 8.0k | Vue / JS | MIT | Web 海报编辑器 | 排除：浏览器 Canvas，缺原生命令行与批处理 |
| jspaint | 7.9k | JS | MIT | Web 版 MS Paint | 排除：网页玩具，无自动化接口 |
| nhn/tui.image-editor | 7.6k | JS | MIT | Web 图像编辑库 | 排除：2023 已归档，Web 库 |
| Pinta | 4.2k | C# / GTK | MIT | 桌面绘图 | 排除：无无头/脚本接口，Linux 集成成本高 |
| viliusle/miniPaint | 3.5k | JS | MIT | Web 图像编辑器 | 排除：Web 应用，无 CLI |
| PhotoFlare | 481 | C++ / Qt | GPL-3.0 | 桌面编辑器 | 排除：GPL 传染 + 无自动化接口 |
| LazPaint | 563 | Pascal / LCL | GPL-3.0 | 桌面绘图 | 排除：GPL + GUI 单机 |
| kImageAnnotator | 95 | C++ / Qt | LGPL | 截图标注库 | 排除：仅标注，不是通用编辑器 |
| **kylejckson/PaintFE** | **434** | **Rust** | **MIT** | **桌面编辑器 + 无头 CLI + Rhai 批处理** | **选中** |

## 2. 选中理由

1. **实用而不臃肿**：24 个工具 + 图层 + 常用滤镜，定位是轻量桌面编辑，不是 Photoshop 替代品；引擎是单个原生可执行文件（约 45 MB）。
2. **UI 友好**：自带完整桌面界面、26 种界面语言、最近持续发版（v1.5.11）；本项目不重造 UI，只把同一引擎开放给宿主应用。
3. **易集成**：`--input/--output/--script` 无头模式 + `--output-dir` 批量 + `--format/--quality/--overwrite` 开关；Rhai 脚本沙箱提供 30 余个稳定函数；另有 `--mcp` 本机桥（默认关闭，需 GUI 开启）。
4. **Linux 原生**：源码可 `cargo build --release`（本项目已在 x86_64 Linux CPU 环境实际编出并跑通）；上游同时提供 Linux/Windows/macOS 官方构建。
5. **许可干净**：MIT，可商用、可闭源分发，只需保留版权与许可声明。
6. **活跃度**：2026 年新项目但迭代频繁，Issue/Release 响应正常；星数不高意味着 API 可能变化，因此本包装层锁定上游 `v1.5.11` 并写入 `VERSION` 校验。

## 3. 已知取舍与风险

- 星数（434）不是候选中最高的；高星项目均为重型桌面套件、RAW 显影、Web 或移动端，不满足“实用 + 可无头集成 + Linux 服务端”的组合。
- 上游无 `--version` 开关：版本号从可执行文件旁的 `VERSION` 文件读取（本项目部署时写入 `1.5.11`）。
- 上游无头 CLI 无 AI 抠图/内容识别类功能；需要这些能力时应在宿主侧另行处理，或等上游新增脚本函数。
- 上游 Rhai 脚本函数集偶尔新增（如 `apply_oil_painting` 等）；升级引擎时运行 `tests/` 即可快速回归。