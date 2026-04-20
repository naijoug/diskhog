#!/bin/bash

# 测试权限检测脚本
# 用于验证完全磁盘访问权限检测是否正常工作

echo "=== DiskHog 权限检测测试 ==="
echo ""

# 检查 TCC 数据库
TCC_DB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
echo "1. 检查 TCC 数据库访问权限..."
if [ -r "$TCC_DB" ]; then
    echo "   ✅ TCC.db 可读 - 有完全磁盘访问权限"
else
    echo "   ❌ TCC.db 不可读 - 可能没有完全磁盘访问权限"
fi
echo ""

# 检查受保护的目录
echo "2. 检查受保护目录访问权限..."

check_directory() {
    local dir="$1"
    local name="$2"
    
    if [ -d "$dir" ]; then
        if [ -r "$dir" ] && [ -x "$dir" ]; then
            # 尝试列出目录内容
            if ls "$dir" > /dev/null 2>&1; then
                echo "   ✅ $name 可访问"
                return 0
            else
                echo "   ❌ $name 存在但无法访问"
                return 1
            fi
        else
            echo "   ❌ $name 存在但无权限"
            return 1
        fi
    else
        echo "   ⚠️  $name 不存在"
        return 2
    fi
}

check_directory "$HOME/Library/Safari" "Safari"
check_directory "$HOME/Library/Mail" "Mail"
check_directory "$HOME/Library/Messages" "Messages"

echo ""
echo "=== 测试完成 ==="
echo ""
echo "如果所有检查都通过 (✅)，说明有完全磁盘访问权限"
echo "如果有失败 (❌)，请在系统设置中授予 DiskHog 完全磁盘访问权限"
echo ""
echo "授权步骤："
echo "1. 打开系统设置"
echo "2. 进入 隐私与安全性 > 完全磁盘访问权限"
echo "3. 添加 DiskHog 并启用"
