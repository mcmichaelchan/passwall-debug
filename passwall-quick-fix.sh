#!/bin/sh
# One-Click Quick Fix for Your Specific Issues
# Run this directly: sh passwall-quick-fix.sh

CONFIG="passwall"

echo "========================================"
echo "  Passwall 一键快速修复"
echo "========================================"
echo ""
echo "根据诊断结果,将自动修复以下问题:"
echo "1. 重建 nftables 透明代理规则"
echo "2. 下载缺失的 geosite.dat"
echo "3. 配置 DNS (SmartDNS)"
echo "4. 添加 AI 服务域名到代理规则"
echo ""
echo "按 Enter 开始,或 Ctrl+C 取消..."
read

# Step 1: Fix nftables rules
echo ""
echo "==> [1/4] 修复 nftables 透明代理规则..."
echo "停止服务..."
/etc/init.d/passwall stop
sleep 2

echo "清理临时文件..."
rm -rf /tmp/etc/${CONFIG}/*
rm -rf /var/lock/${CONFIG}*.lock

echo "重启防火墙..."
/etc/init.d/firewall restart
sleep 3

echo "启动 Passwall..."
/etc/init.d/passwall start
sleep 5

if nft list ruleset 2>/dev/null | grep -q "passwall"; then
    echo "✓ nftables 规则已生成"
else
    echo "✗ nftables 规则生成失败,请查看日志"
fi

# Step 2: Download geosite.dat
echo ""
echo "==> [2/4] 下载 geosite.dat..."
mkdir -p /usr/share/v2ray

if [ -f "/usr/share/v2ray/geosite.dat" ]; then
    echo "geosite.dat 已存在,跳过下载"
else
    echo "使用 ghproxy 镜像下载..."
    if command -v wget >/dev/null 2>&1; then
        wget -q -O /usr/share/v2ray/geosite.dat \
            "https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
    elif command -v curl >/dev/null 2>&1; then
        curl -s -L -o /usr/share/v2ray/geosite.dat \
            "https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
    fi

    if [ -f "/usr/share/v2ray/geosite.dat" ] && [ -s "/usr/share/v2ray/geosite.dat" ]; then
        echo "✓ geosite.dat 下载成功"
    else
        echo "✗ geosite.dat 下载失败,尝试使用 LuCI 界面规则更新"
    fi
fi

# Step 3: Configure DNS
echo ""
echo "==> [3/4] 配置 DNS (SmartDNS)..."
uci set ${CONFIG}.@global[0].dns_mode='smartdns'
uci set ${CONFIG}.@global[0].up_china_dns='223.5.5.5'
uci set ${CONFIG}.@global[0].up_trust_dns='tcp://8.8.8.8'
uci commit ${CONFIG}
echo "✓ DNS 已配置"

# Step 4: Add AI domains to proxy rules
echo ""
echo "==> [4/4] 添加 AI 服务域名..."
PROXY_HOST_FILE="/usr/share/passwall/rules/proxy_host"

if [ ! -f "${PROXY_HOST_FILE}" ]; then
    touch "${PROXY_HOST_FILE}"
fi

for domain in openai.com anthropic.com chatgpt.com; do
    if ! grep -q "^${domain}$" "${PROXY_HOST_FILE}" 2>/dev/null; then
        echo "${domain}" >> "${PROXY_HOST_FILE}"
        echo "✓ 已添加 ${domain}"
    fi
done

# Final restart
echo ""
echo "==> 重启 Passwall 应用所有更改..."
/etc/init.d/passwall restart
sleep 5

# Verification
echo ""
echo "========================================"
echo "  验证结果"
echo "========================================"

# Check process
if pgrep v2ray >/dev/null 2>&1; then
    echo "✓ V2ray 进程运行中"
else
    echo "✗ V2ray 进程未运行"
fi

# Check nftables
if nft list ruleset 2>/dev/null | grep -q "passwall"; then
    echo "✓ nftables 规则已生成"
else
    echo "✗ nftables 规则缺失 (这是主要问题!)"
fi

# Check geosite
if [ -f "/usr/share/v2ray/geosite.dat" ]; then
    echo "✓ geosite.dat 存在"
else
    echo "✗ geosite.dat 缺失"
fi

# Test DNS
echo ""
echo "测试 DNS 解析..."
if nslookup google.com >/dev/null 2>&1; then
    echo "✓ DNS 解析正常"
else
    echo "✗ DNS 解析失败"
fi

# Test network
echo ""
echo "测试代理连接 (稍等...)..."
if timeout 5 curl -I -s https://www.google.com >/dev/null 2>&1; then
    echo "✓ 可以访问 Google"
else
    echo "✗ 无法访问 Google"
fi

echo ""
echo "========================================"
echo "  修复完成!"
echo "========================================"
echo ""
echo "如果 nftables 规则仍然缺失,请:"
echo "1. 检查日志: tail -50 /tmp/log/passwall.log"
echo "2. 查看防火墙状态: /etc/init.d/firewall status"
echo "3. 尝试手动加载规则:"
echo "   ls -l /tmp/etc/passwall/rule.nft"
echo "   nft -f /tmp/etc/passwall/rule.nft"
echo ""
echo "如果还有问题,尝试切换到全局代理模式:"
echo "   uci set passwall.@global[0].tcp_proxy_mode='global'"
echo "   uci commit passwall"
echo "   /etc/init.d/passwall restart"
echo ""
