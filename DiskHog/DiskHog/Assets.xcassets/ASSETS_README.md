# DiskHog 资源目录

## 概述

此目录包含 DiskHog 应用的所有视觉资源，包括图标、颜色和图像。

## 目录结构

```
Assets.xcassets/
├── AppIcon.appiconset/          # 应用程序图标
├── MenuBarIcon.imageset/        # 菜单栏图标
├── AccentColor.colorset/        # 强调色
└── Contents.json                # 资源目录配置
```

## 资源类型

### 1. 应用图标 (AppIcon)
- **用途**: Dock、Finder、启动台中显示的应用图标
- **格式**: PNG 或 PDF
- **尺寸**: 16x16 到 512x512（1x 和 2x）

### 2. 菜单栏图标 (MenuBarIcon)
- **用途**: macOS 菜单栏中显示的图标
- **格式**: PDF（矢量）
- **尺寸**: 16x16 点
- **特性**: 支持深色模式，模板渲染

### 3. 强调色 (AccentColor)
- **用途**: 应用的主题强调色
- **支持**: 浅色和深色模式

## 当前状态

目前使用 SF Symbols 的 "externaldrive.fill" 作为临时图标。
需要设计师创建自定义图标以提供更好的品牌识别度。

详细的图标规格说明请查看各子目录中的 README.md 文件。
