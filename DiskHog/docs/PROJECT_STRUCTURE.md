# DiskHog 项目结构

## 目录说明

```
DiskHog/
├── DiskHog/                    # 主应用代码
│   ├── Models/                 # 数据模型
│   ├── Views/                  # SwiftUI 视图
│   ├── ViewModels/             # 视图模型
│   ├── Services/               # 业务逻辑服务
│   └── Assets.xcassets/        # 资源文件
├── DiskHogTests/               # 单元测试
├── DiskHogUITests/             # UI 测试
├── docs/                       # 📚 所有文档
│   ├── README.md               # 项目说明
│   ├── BUILD_README.md         # 构建说明
│   ├── BUILD_CONFIGURATION.md  # 构建配置
│   ├── TESTING_GUIDE.md        # 测试指南
│   ├── ACCESSIBILITY.md        # 无障碍功能
│   ├── DISTRIBUTION_CHECKLIST.md # 发布检查清单
│   ├── TASK_21_SUMMARY.md      # 任务总结
│   ├── OPTIMIZATION_SUMMARY.md # 优化总结
│   └── .project-setup.md       # 项目设置
└── scripts/                    # 🔧 所有脚本
    ├── build-release.sh        # 发布构建
    ├── build-and-package.sh    # 构建和打包
    ├── create-dmg.sh           # 创建 DMG
    └── verify-build-config.sh  # 验证构建配置
```

## 快速导航

### 开发文档
- 开始开发: `docs/README.md`
- 构建应用: `docs/BUILD_README.md`
- 运行测试: `docs/TESTING_GUIDE.md`

### 构建脚本
- 开发构建: `xcodebuild` 或 Xcode
- 发布构建: `scripts/build-release.sh`
- 创建安装包: `scripts/create-dmg.sh`

### 最新更新
查看 `docs/OPTIMIZATION_SUMMARY.md` 了解最新的优化和 bug 修复。
