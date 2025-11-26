#!/bin/sh
# Debug nftables rules issue
# This is the CRITICAL issue preventing proxy from working

CONFIG="passwall"

echo "========================================"
echo "  nftables 规则调试"
echo "========================================"
echo ""
echo "这是导致无法翻墙的关键问题!"
echo "没有 nftables 规则,流量不会被转发到代理。"
echo ""

# Check 1: Is nftables installed?
echo "==> 检查 nftables 安装状态..."
if command -v nft >/dev/null 2>&1; then
    NFT_VERSION=$(nft -v 2>&1)
    echo "✓ nftables 已安装: ${NFT_VERSION}"
else
    echo "✗ nftables 未安装!"
    echo "安装: opkg update && opkg install nftables"
    exit 1
fi

# Check 2: Current nftables rules
echo ""
echo "==> 检查当前 nftables 规则..."
echo "所有表:"
nft list tables 2>/dev/null

echo ""
echo "搜索 passwall 相关规则:"
if nft list ruleset 2>/dev/null | grep -q "passwall"; then
    echo "✓ 找到 passwall 规则"
    nft list ruleset 2>/dev/null | grep -B 2 -A 5 "passwall" | head -30
else
    echo "✗ 未找到 passwall 规则"
fi

# Check 3: Passwall rule file
echo ""
echo "==> 检查 Passwall 规则文件..."
RULE_FILE="/tmp/etc/${CONFIG}/rule.nft"
if [ -f "$RULE_FILE" ]; then
    echo "✓ 规则文件存在: ${RULE_FILE}"
    echo "文件大小: $(du -h ${RULE_FILE} | awk '{print $1}')"
    echo ""
    echo "规则文件内容 (前 50 行):"
    head -50 "$RULE_FILE"
else
    echo "✗ 规则文件不存在: ${RULE_FILE}"
    echo ""
    echo "这说明 Passwall 没有生成规则文件!"
    echo "可能的原因:"
    echo "1. nftables.sh 脚本执行失败"
    echo "2. 配置错误导致脚本跳过规则生成"
    echo "3. 权限问题"
fi

# Check 4: Firewall status
echo ""
echo "==> 检查防火墙状态..."
/etc/init.d/firewall status

# Check 5: Passwall nftables script
echo ""
echo "==> 检查 Passwall nftables 脚本..."
NFTABLES_SCRIPT="/usr/share/passwall/nftables.sh"
if [ -f "$NFTABLES_SCRIPT" ]; then
    echo "✓ nftables 脚本存在"
    echo "权限: $(ls -l ${NFTABLES_SCRIPT} | awk '{print $1,$3,$4}')"
else
    echo "✗ nftables 脚本不存在!"
fi

# Check 6: Check if iptables mode is enabled instead
echo ""
echo "==> 检查是否意外启用了 iptables 模式..."
if [ -f "/tmp/etc/${CONFIG}/iptables.sh" ]; then
    echo "⚠ 发现 iptables 脚本"
fi

if command -v iptables >/dev/null 2>&1; then
    echo "检查 iptables 规则:"
    iptables -t nat -L -n 2>/dev/null | grep -i passwall
    iptables -t mangle -L -n 2>/dev/null | grep -i passwall
fi

# Check 7: Recent log entries
echo ""
echo "==> 查看最近的 Passwall 日志..."
if [ -f "/tmp/log/${CONFIG}.log" ]; then
    echo "最近 30 行日志:"
    tail -30 "/tmp/log/${CONFIG}.log"

    echo ""
    echo "日志中的防火墙相关条目:"
    grep -i "防火墙\|firewall\|nftables\|规则" "/tmp/log/${CONFIG}.log" | tail -10
else
    echo "✗ 日志文件不存在"
fi

# Check 8: Passwall configuration
echo ""
echo "==> 检查 Passwall 配置..."
echo "全局配置:"
uci show ${CONFIG}.@global[0] | grep -E "enabled|tcp_node|tcp_proxy_mode|udp"

# Suggested fixes
echo ""
echo "========================================"
echo "  建议的修复步骤"
echo "========================================"
echo ""

if [ ! -f "$RULE_FILE" ]; then
    echo "由于规则文件不存在,建议:"
    echo ""
    echo "1. 尝试手动重启服务生成规则:"
    echo "   /etc/init.d/passwall stop"
    echo "   rm -rf /tmp/etc/passwall/*"
    echo "   /etc/init.d/passwall start"
    echo "   sleep 5"
    echo "   ls -l /tmp/etc/passwall/rule.nft"
    echo ""
    echo "2. 如果还是不生成,检查是否配置问题:"
    echo "   uci show passwall | grep -E 'tcp_node|enabled'"
    echo ""
    echo "3. 查看详细启动日志:"
    echo "   /etc/init.d/passwall stop"
    echo "   /etc/init.d/passwall start 2>&1 | tee /tmp/passwall-start.log"
    echo ""
    echo "4. 尝试切换透明代理模式 (如果当前是 nftables,可能配置有问题):"
    echo "   在 LuCI 界面: 服务 -> PassWall -> 基本设置"
    echo "   检查 '透明代理' 选项是否正确选择了 'nftables'"
else
    echo "规则文件存在但未加载,建议:"
    echo ""
    echo "1. 尝试手动加载规则:"
    echo "   nft -f ${RULE_FILE}"
    echo ""
    echo "2. 检查规则语法:"
    echo "   nft -c -f ${RULE_FILE}"
    echo ""
    echo "3. 查看加载错误:"
    echo "   nft -f ${RULE_FILE} 2>&1"
    echo ""
    echo "4. 如果手动加载成功,说明自动加载机制有问题:"
    echo "   检查防火墙 hooks 配置"
fi

echo ""
echo "5. 作为临时解决方案,可以尝试切换到全局代理模式测试:"
echo "   uci set passwall.@global[0].tcp_proxy_mode='global'"
echo "   uci commit passwall"
echo "   /etc/init.d/passwall restart"
echo ""

# Offer quick fix
echo ""
echo "========================================"
echo "是否现在尝试自动修复? (y/n)"
read -r answer

if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    echo ""
    echo "执行自动修复..."

    echo "1. 停止服务..."
    /etc/init.d/passwall stop
    sleep 2

    echo "2. 清理临时文件和锁..."
    rm -rf /tmp/etc/${CONFIG}/*
    rm -rf /var/lock/${CONFIG}*.lock

    echo "3. 清空现有 nftables 规则..."
    nft flush ruleset 2>/dev/null

    echo "4. 重启防火墙..."
    /etc/init.d/firewall restart
    sleep 3

    echo "5. 启动 Passwall..."
    /etc/init.d/passwall start
    sleep 5

    echo ""
    echo "验证结果:"
    if [ -f "$RULE_FILE" ]; then
        echo "✓ 规则文件已生成"

        if nft list ruleset 2>/dev/null | grep -q "passwall"; then
            echo "✓ nftables 规则已加载"
            echo ""
            echo "成功! 请测试网络连接:"
            echo "  curl -I https://www.google.com"
        else
            echo "⚠ 规则文件存在但未加载到 nftables"
            echo "尝试手动加载..."
            nft -f "$RULE_FILE" 2>&1

            if nft list ruleset 2>/dev/null | grep -q "passwall"; then
                echo "✓ 手动加载成功!"
            else
                echo "✗ 手动加载也失败,查看错误信息:"
                nft -f "$RULE_FILE"
            fi
        fi
    else
        echo "✗ 规则文件仍未生成"
        echo ""
        echo "查看启动日志:"
        tail -50 /tmp/log/${CONFIG}.log
    fi
else
    echo "已取消"
fi

echo ""
echo "调试完成"
