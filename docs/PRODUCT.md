# PaintFE-LF 产品说明（PRODUCT）

## 一句话定位

PaintFE-LF 是**独立图片编辑器工具项目**，同时是**可被 API/宿主调用的内置图片编辑器**：既可以直接打开、编辑、保存图片，也可以通过标准宿主协议/API 集成进其他 APP。基于开源 PaintFE v1.5.11（MIT）源码级改造，保留原生桌面编辑器体验。

## 目标用户与场景

- **普通用户（独立工具）**：不想安装重型修图软件，需要打开图片、画笔/裁剪/调色/图层/滤镜后直接保存或另存。
- **宿主 APP 用户（API/宿主调用）**：在桌面应用中点击「编辑图片」拉起专业 GUI 编辑器，编辑完点「完成并返回」把结果交回宿主；取消则保留原图。
- **批量/服务场景**：继续使用 LingoFuse 无头服务 API（28 操作）。

## 双形态交付

- 独立工具：`./paintfe-lf <图片>` 或 Release 便携包 `PaintFE-LF/paintfe-lf`，Linux x86_64 原生运行，`Ctrl+S` 保存、`Ctrl+Shift+S` 另存。
- API/宿主调用：`PaintFE <原图> --return-output <输出> --return-meta <meta>`，Pascal 单元 `clients/pascal/PaintFE.Editor.Host.pas`，也接入 ImageEditorPool 的 `paintfe-lf` 选项。
- 站点分类：zpascal.net「工具与应用 / 桌面应用 + 创作与媒体工具」，并保留图形图像等领域归属。

## 成功标准（DoD）

- 独立模式：真实打开图片 → 画笔编辑 → 保存/另存，输出文件与源图存在像素差异。
- 宿主 API 模式：画笔编辑 → 点击「完成并返回」→ 输出图 + `status=ok` meta；关窗取消 → `status=cancelled` 且不改原图。
- 构建、测试、文档、门禁、GitHub/Gitee、zpascal.net、Z-UpdateCenter、知识库闭环。
