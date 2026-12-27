# PaintFE-LF 许可协议统一说明

> 适用项目：`PaintFE-LF`（GitHub：`PassByYou888/PaintFE-LF`，Gitee：`passbyyou888/PaintFE-LF`）
> 规范版本：Z 系开源项目《许可协议统一规范》v1.0（2026-12-21）

## 1. 结论速览

- 项目定位：PaintFE-LF — 实用图片编辑服务的 LingoFuse + Pascal 接入层：一个 `paintfe.edit` 请求完成裁剪、缩放、旋转、调色与滤镜，底层由 MIT 许可的 PaintFE 无头引擎执行。
- 根许可：**Apache-2.0**
- SPDX 标识：`Apache-2.0`
- 版权归属：Copyright (C) 2026 老张（PassByYou888）；上游 PaintFE 归原作者；LingoFuse 归其作者
- 根许可全文：`LICENSE`
- 第三方材料登记：`THIRD_PARTY_NOTICES.md` + `LICENSES/`
- 商业分发关注度：**低**。上游为 MIT，LingoFuse 与 Z 系单元为 Apache-2.0；保留版权与许可声明即可。

## 2. 原创部分与许可范围

本仓库作者原创的 Python 服务（`paintfelf`）、Pascal 客户端（`clients/pascal/PaintFE.*`）、脚本、示例与文档按 `Apache-2.0` 发布。`LICENSES/` 存放第三方/参考许可全文（如已附）；第三方文件不因收入本仓库而改变其原许可。

## 3. 第三方组件与派生来源

- `vendor/lingofuse/`：LingoFuse Python 绑定（Apache-2.0），与 zCaption-LF 同源。
- `clients/pascal/lf/lingofuse_import.pas`、`lingofuse_helper.pas`：LingoFuse Pascal 绑定（Apache-2.0）。
- 实际编辑引擎 `PaintFE`：上游 `kylejckson/PaintFE`（MIT），**不随仓库打包**；构建/部署脚本只负责获取并按上游许可使用。
- 完整逐项归属见 `THIRD_PARTY_NOTICES.md`；源文件头另有声明的，以源文件头为准。

## 4. 非代码资产、预编译产物与外部依赖

- `deploy/`、`deploy_linux/` 下的 LingoFuse 原生库与 PaintFE 可执行文件由 `.gitignore` 排除，按来源保留其上游许可（Apache-2.0 / MIT）。
- Python 运行时、Pillow（可选）、Rust 工具链、FPC/Lazarus 由使用者按 `docs/DEPENDENCIES.md` 安装，不随仓库打包。
- Demo 照片素材按 Pexels License 使用，仅用于展示。