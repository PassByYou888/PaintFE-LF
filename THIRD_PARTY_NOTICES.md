# 第三方组件与许可登记（THIRD_PARTY_NOTICES）

本仓库原创代码与文档按 Apache-2.0 发布。下列第三方材料不因收入本仓库而改变其原许可；仓库不打包它们的二进制文件，由使用者在部署时按上游方式获取。

## 1. PaintFE（上游图像编辑引擎）

- 项目：PaintFE — https://github.com/kylejckson/PaintFE
- 版本基线：v1.5.11
- 许可：MIT License
- 用途：本项目通过其无头 CLI（`--input/--output/--script`）与 Rhai 脚本执行实际图像编辑；`src/paintfelf/ops.py` 生成其脚本调用。
- 说明：仓库不包含其源码与二进制；`scripts/build_linux.sh` 与 `scripts/fetch_engine.py` 仅提供获取方式。

```text
MIT License

Copyright (c) PaintFE authors (kylejckson/PaintFE)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## 2. LingoFuse 运行时与 Python 绑定

- 组件：`vendor/lingofuse/`（Python 绑定，随仓库提交）；`libLingoFuse.so` / `LingoFuse64.dll` 等原生库（不随仓库提交）
- 版权：LingoFuse 项目作者（Z 系，PassByYou888）
- 许可：随 LingoFuse 项目许可（Apache-2.0）；运行时二进制按 LingoFuse 预编译包原样分发
- 用途：本机/局域网 IPC 服务注册与 JSON 调用

## 3. Z 系 Pascal 核心单元（仅 Demo 与客户端编译期需要）

- 组件：`Z.Core`、`Z.PascalStrings`、`Z.UPascalStrings`、`Z.Json`、`Z.UnicodeMixedLib`、`Z.ListEngine`、`Z.ShellRunner` 等
- 版权：Z 系作者（PassByYou888）
- 许可：Apache-2.0
- 说明：仓库 `demos/` 按宿主环境约定引用本地 `zcore/`，本仓库不重复打包全部核心单元源码；`clients/pascal/lf/lingofuse_import.pas` 与 `lingofuse_helper.pas` 为 LingoFuse 官方 Pascal 绑定，随客户端一起提供。

## 4. 测试素材

- `tests/assets/sample.png` / `sample.jpg`：本项目用脚本生成的几何图形合成图，无第三方版权。
- `demos/assets/`：真实照片素材（如 `park_dog.jpg`），来源 Pexels，按 Pexels License 使用（仅作 Demo 展示，不改变原许可）。

## 5. 可选 Python 依赖

- Pillow（Pillow License，HPND 风格）：仅 `paintfe.probe` 使用，不随仓库分发。